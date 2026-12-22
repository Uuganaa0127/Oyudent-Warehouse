import {test} from 'node:test';
import assert from 'node:assert/strict';

test('Local export is visible in both learning and product export, even on a PC without AI', async t=>{
  const nodes=new Map();
  function get(key){
    if(!nodes.has(key))nodes.set(key,{
      querySelector:get,querySelectorAll:()=>[],isConnected:true,classList:{toggle(){}},
      addEventListener(){},showModal(){this.open=true},focus(){},replaceChildren(){}
    });
    return nodes.get(key);
  }
  const previous={fetch:globalThis.fetch,FormData:globalThis.FormData};
  t.after(()=>{Object.assign(globalThis,previous);delete globalThis.document;delete globalThis.window});
  globalThis.document={querySelector:get};
  globalThis.window={addEventListener(){}};
  const calls=[];
  const state={pc:{ai:false,internet:false},training:{},model:{versions:[]},
    evaluation:{runs:[]},count:0,corrections:[],train:4,eval:1,approved:5};
  globalThis.fetch=async (url,opts)=>{
    assert.equal(url,'/api');
    const request=JSON.parse(opts.body);
    calls.push(request);
    const answer={learning:state,export:{ok:true},folder:{ok:true},
      terms:[{en:'Test <product>',mn:'Туршилт'}],
      productSearch:{items:[],warning:'Nothing found'}}[request.action];
    assert.ok(answer,'Unexpected request');
    return {ok:true,json:()=>answer};
  };
  const {showLearning}=await import('../public/learning.js');
  const {showExport,trainingFiles}=await import('../public/exporter.js');
  const folder='Example & <test>';
  await showLearning({refresh:async()=>{},folder});
  const markup=get('.lr').innerHTML;
  for(const name of ['Approved-training.jsonl','Unsloth-train.jsonl','Unsloth-eval.jsonl','Approved.csv','Approved.json']){
    assert.ok(markup.includes(name));
  }
  assert.match(markup,/Example &amp; &lt;test&gt;/);
  assert.match(markup,/dataset-export/);
  assert.match(trainingFiles({approved:0},''),/dataset-export[^>]+disabled/);
  await Promise.all([get('#dataset-export').onclick(),get('#dataset-export').onclick()]);
  assert.match(get('#dataset-status').textContent,/JSONL/);
  await get('#dataset-open').onclick();
  get('[data-ex-brand]').value='all';
  showExport({records:[{brand:'X',approved:true},{brand:'Y',approved:false}],folder});
  assert.match(get('#modal').innerHTML,/dataset-export/);
  assert.match(get('#modal').innerHTML,/Баталсан 1 бараа/);
  await get('#dataset-export').onclick();
  assert.deepEqual(calls,[{action:'learning'},{action:'export'},{action:'folder'},{action:'export'}]);

  // The glossary must stay editable after the first term is saved.
  const {glossary}=await import('../public/library.js');
  await glossary();
  assert.match(get('#termRows').innerHTML,/Test &lt;product&gt;/);
  assert.match(get('#termRows').innerHTML,/data-edit="0"/);
  assert.match(get('#termRows').innerHTML,/data-remove="0"/);

  // No search happens until the operator explicitly submits the filters.
  const {findProducts}=await import('../public/search.js');
  const form=get('form');
  form.elements=Object.fromEntries(['query','ref','brand','size','packaging','language'].map(k=>[k,get(k)]));
  globalThis.FormData=class {
    constructor(form){this.form=form}
    *[Symbol.iterator](){for(const [k,v] of Object.entries(this.form.elements))yield [k,v.value]}
  };
  const filters={query:'Cement',ref:'001',brand:'Test',size:'5g',packaging:'1 kit',language:'auto'};
  await findProducts(()=>assert.fail('Unexpected selection'),filters);
  assert.equal(calls.at(-1).action,'terms');
  await form.onsubmit({preventDefault(){}});
  assert.deepEqual(calls.at(-1),{...filters,action:'productSearch'});
  assert.equal(get('.ps-assist').hidden,false);
});
