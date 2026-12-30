import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import ts from 'typescript'
import { fixture, fixtureLoader, root } from './unified-order-fixtures.mjs'

function hookHarness() {
  const recheckRef={current:null}
  let slot, quotation = { saved: false, revision: 'one' }, effects = [], layout = []
  const { load } = fixtureLoader(fixture())
  // The generic fixture's legacy shared-hook override is intentionally bypassed:
  // this harness executes the actual hook with a stateful React port.
  const code = ts.transpileModule(readFileSync('components/order/configuration-save-state.tsx', 'utf8'), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } }).outputText
  const actual = { exports: {} }
  const port = { ...React, useContext: () => quotation, useRef: () => recheckRef,
    useState: initial => { slot ??= typeof initial === 'function' ? initial() : initial; return [slot, update => { slot = typeof update === 'function' ? update(slot) : update }] },
    useEffect: effect => effects.push(effect), useLayoutEffect: effect => layout.push(effect) }
  new Function('exports', 'require', 'module', code)(actual.exports, name => name === 'react' ? port : name === 'react/jsx-runtime' ? { jsx: React.createElement } : load('lib/order/configuration-save.ts'), actual)
  return { quote: value => { quotation = value }, render: (scope, value, saved, options) => { effects=[]; layout=[]; const result=actual.exports.useConfigurationSave(scope,value,saved,options); return { ...result, commit: () => { layout.forEach(effect=>effect()); effects.forEach(effect=>effect()) } } } }
}

test('first configuration needs Save; success disables it; edits and failed saves stay retryable', () => {
  const h=hookHarness(), original={paper:'a4',copies:2}, changed={paper:'long',copies:3}
  let state=h.render('customer:draft-A',original,original)
  assert.equal(state.needsSave,true,'prefilled defaults are not an acknowledged quotation')
  state.markSaved(); assert.equal(h.render('customer:draft-A',original,original).needsSave,false)
  assert.equal(h.render('customer:draft-A',changed,original).needsSave,true)
  assert.equal(h.render('customer:draft-A',changed,original).needsSave,true,'an error supplies no successful acknowledgement')
  state=h.render('customer:draft-A',changed,original); state.markSaved()
  assert.equal(h.render('customer:draft-A',changed,original).needsSave,false)
  assert.equal(h.render('customer:draft-A',original,original).needsSave,true,'the latest save replaces the older selection')
})

test('returning to the last saved selection disables Save and requests a read, not another mutation', () => {
  const h=hookHarness(), saved={paper:'a4',copies:2};let reads=0
  h.quote({saved:true,revision:'one'})
  assert.equal(h.render('guest:draft-A',saved,saved).needsSave,false)
  assert.equal(h.render('guest:draft-A',{...saved,copies:3},saved).needsSave,true)
  const reverted=h.render('guest:draft-A',saved,saved,{reconcile:()=>reads++})
  assert.equal(reverted.needsSave,false);reverted.commit();assert.equal(reads,1)
  reverted.requireSave(); assert.equal(h.render('guest:draft-A',saved,saved).needsSave,true,'failed quote recovery can be retried explicitly')
})

test('old completion cannot acknowledge a different order, file scope or server revision', () => {
  const h=hookHarness(), original={copies:1}, changed={copies:2}
  const old=h.render('account-A:draft-A:file-A',original,original)
  h.render('account-B:draft-B:file-B',changed,changed)
  old.markSaved(); assert.equal(h.render('account-B:draft-B:file-B',changed,changed).needsSave,true)
  const pending=h.render('account-B:draft-B:file-B',changed,changed)
  h.quote({saved:false,revision:'two'}); h.render('account-B:draft-B:file-C',changed,changed)
  pending.markSaved(); assert.equal(h.render('account-B:draft-B:file-C',changed,changed).needsSave,true)
})

test('new server configuration cannot admit an older local selection as current', () => {
  const h=hookHarness();let invalidations=0
  h.quote({saved:true,revision:'one'})
  const state=h.render('draft-A',{copies:2},{copies:3},{invalidate:()=>invalidations++})
  assert.equal(state.needsSave,true);state.commit();assert.equal(invalidations,1)
})

for (const role of ['registered','guest','manual']) {
  for (const service of ['bw_print','colored_print','book_binding','photo_print',...(role==='registered'?['tarpaulin_printing']:[])]) {
    test(`${role} ${service}: real saved controls disable Save; unquoted defaults leave it enabled`, () => {
      const data=fixture(service), { load }=fixtureLoader(data, { modules: { [resolve(root,'components/order/unified-order-workflow.tsx')]: { useUnifiedOrder: () => ({ preferences:{},current:true,frozen:false,stage(){},invalidate(){},start(){},finish(){},saved(){},recheck(){} }) } } })
      const Provider=load('components/order/configuration-save-state.tsx').ConfigurationSaveProvider
      const document=service==='bw_print'||service==='colored_print'
      const configuration={...data.configuration,...(document?{finishing_availability:null}:{})}
      let Form, props
      if(role==='manual') {
        Form=load('components/staff/manual-configuration-form.tsx').ManualConfigurationForm
        props={configuration,pages:[],quoteCurrent:true,onSaved(){},onBack(){},onPendingChange(){},onDirty(){}}
      } else if(role==='registered') {
        if(service==='book_binding'){Form=load('app/order/draft/[submissionId]/configuration/book-binding-configuration-form.tsx').BookBindingConfigurationForm;props={initialConfiguration:configuration}}
        else if(document){Form=load('app/order/draft/[submissionId]/configuration/bw-print-configuration-form.tsx').BwPrintConfigurationForm;props={initialConfiguration:configuration,blankPageKeys:[],printablePageKeys:[]}}
        else if(service==='photo_print'){Form=load('app/order/draft/[submissionId]/photo-print-setup.tsx').PhotoPrintSetup;props={configuration,showPricing:false}}
        else{Form=load('app/order/draft/[submissionId]/configuration/tarpaulin-configuration-form.tsx').TarpaulinConfigurationForm;props={catalog:configuration,fileId:'file-A'}}
      } else {
        const file=service==='photo_print'?'photo-print':service==='book_binding'?'book-binding':service==='colored_print'?'colored-print':'bw-print'
        const name={bw_print:'GuestBwPrintForm',colored_print:'GuestColoredPrintForm',book_binding:'GuestBookBindingForm',photo_print:'GuestPhotoPrintForm'}[service]
        Form=load(`app/guest/order/draft/[submissionId]/configuration/${file}-form.tsx`)[name];props={configuration,blankPageKeys:[],printablePageKeys:[],showPricing:false}
      }
      for(const quoted of [false,true]) {
        const html=renderToStaticMarkup(React.createElement(Provider,{saved:quoted,revision:'fixture'},React.createElement(Form,{...props,hasSavedConfiguration:quoted})))
        const buttons=[...html.matchAll(/<button\b[^>]*>[\s\S]*?<\/button>/g)].map(match=>match[0])
        const save=buttons.find(button=>/>\s*(?:Save|Save and Review Cost|Review Photo Print Order|Save Configuration and Review|Update Itemized Cost)\s*<\/button>/.test(button))
        assert.ok(save,html.slice(-1200))
        assert.equal(/\bdisabled=""/.test(save),quoted,save)
        assert.doesNotMatch(html,/Saved\. Updating|>Saved\.<\/p>/)
      }
    })
  }
}

test('registered unified photo setup waits for an option without showing a manual save', () => {
  const data = fixture('photo_print')
  const { load } = fixtureLoader(data, { modules: {
    [resolve(root,'components/order/unified-order-workflow.tsx')]: { useUnifiedOrder: () => ({ deferWhileRefreshing:true, frozen:false }) },
  } })
  const Form = load('app/order/draft/[submissionId]/photo-print-setup.tsx').PhotoPrintSetup
  const html = renderToStaticMarkup(React.createElement(Form, {
    configuration: { ...data.configuration, options:data.configuration.options.map(item => ({...item,category:'package'})), selected_option_code:null }, showPricing:false,
  }))
  assert.match(html, /name="photo_option"/)
  assert.doesNotMatch(html, /name="photo_option"[^>]*checked=""|type="submit"/)
})

test('comparison normalizes numeric inputs and ignores inactive finishing fields', () => {
  const { load }=fixtureLoader(fixture())
  const { bookSelection, printSelection, configurationSelectionKey:key }=load('lib/order/configuration-save.ts')
  assert.equal(key(bookSelection('a4','2','0','1')),key(bookSelection('a4',2,0,1)))
  assert.notEqual(key(bookSelection('a4','02',0,1)),key(bookSelection('a4',2,0,1)))
  assert.notEqual(key(bookSelection('a4','',0,1)),key(bookSelection('a4',0,0,1)))
  assert.equal(key(printSelection('a4',null,2,'none',1,{a:1})),key(printSelection('a4',null,'2','none',9,{b:2})))
  assert.notEqual(key(printSelection('a4',null,2,'folder_short',1,{})),key(printSelection('a4',null,2,'folder_short',2,{})))
  assert.equal(key(printSelection('a4',null,2,'lamination',1,{a:1,b:2})),key(printSelection('a4',null,2,'lamination',5,{b:2,a:1})))
})

test('artwork recheck preserves a saved mutation scope and restores only matching protected selections', async () => {
  const slots=[],refs=[];let cursor=0,refCursor=0,effects=[],layout=[],authority,refreshes=0
  const mock={...React,useState(initial){const i=cursor++;if(!(i in slots))slots[i]=typeof initial==='function'?initial():initial;return [slots[i],next=>{slots[i]=typeof next==='function'?next(slots[i]):next}]},
    useRef(initial){const i=refCursor++;return refs[i]??(refs[i]={current:initial})},useCallback:fn=>fn,
    useEffect:fn=>effects.push(fn),useLayoutEffect:fn=>layout.push(fn)}
  const {load}=fixtureLoader(fixture('photo_print'),{react:mock,router:{refresh:()=>refreshes++}})
  const Wrapper=load('components/order/unified-order-workflow.tsx').UnifiedOrderWorkflow
  function render(next=authority){authority=next;cursor=0;refCursor=0;effects=[];layout=[];const wrapper=Wrapper({photo:authority,revision:'render',children:null});const provider=wrapper.type(wrapper.props);layout.forEach(fn=>fn());return provider.props.value}
  let state=render({scope:'branch-A:file-A',configuration:'two',quotation:'two'})
  const cleanup=effects[0]();state.photoChanged('two');state=render()
  const request={selection:'three'};state.invalidate();state.photoChanged('three');state=render();state.start(request);state=render();state.saved(request);state.finish(request);state=render()
  state=render({scope:'branch-B:file-A',configuration:'three',quotation:'three'});assert.equal(state.current,false)
  state.recheck();await new Promise(resolve=>setTimeout(resolve,0))
  state=render({...authority});state=render();assert.equal(state.current,false,'a read must not replace the saved branch-A mutation with branch-B authority')
  state=render({scope:'branch-A:file-A',configuration:'three',quotation:'three'});assert.equal(state.current,true)
  state.invalidate();state.photoChanged('four');state=render();state.photoChanged('three');state=render();assert.equal(state.current,false)
  state.recheck();await new Promise(resolve=>setTimeout(resolve,0));state=render({...authority});state=render();assert.equal(state.current,true,'reverting to the exact protected configuration is recovered by a read')
  assert.ok(refreshes>=1);cleanup()
})

test('an unverifiable quote response cannot start repeated recovery reads', () => {
  const h=hookHarness(),saved={copies:2};let reads=0
  h.quote({saved:true,revision:'one'})
  h.render('draft-A',saved,saved,{confirmedCurrent:true}).commit()
  h.render('draft-A',saved,saved,{reconcile:()=>reads++}).commit()
  h.quote({saved:true,revision:'two'})
  h.render('draft-A',saved,saved,{reconcile:()=>reads++}).commit()
  h.render('draft-A',saved,saved,{reconcile:()=>reads++}).commit()
  assert.equal(reads,1,'new render IDs and callback identities cannot retry an unverifiable read')
  h.render('draft-A',{copies:3},saved).commit()
  h.render('draft-A',saved,saved,{reconcile:()=>reads++}).commit()
  assert.equal(reads,2,'a new edit/revert permits one new verification')
})
