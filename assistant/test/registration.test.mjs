import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,readFileSync,rmSync,mkdirSync,readdirSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {makeWarehouse,requestText} from './fixtures/pc.mjs';
import {generatedCode} from '../variants.mjs';

const draft={title:'Ceramic',ref:'0014',brand:'VITA',category:'Dental',mnName:'Шаазан',source:'Ceramic.',
  mn:'Өнгөт шаазан.',en:'Colored ceramic.',variants:[
    {barCode:'000127',unitCode:'pc',colorCode:'A1',weight:'2 g',sizeCode:'M'},
    {barCode:'000128',unitCode:'pc',colorCode:'A2',weight:'2 g',sizeCode:'M'}]};
const image=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/lVwAAAAASUVORK5CYII=','base64');
function fixture(t){
 const dir=mkdtempSync(join(tmpdir(),'register-')),drive=join(dir,'drive');
 mkdirSync(drive);
 const rows=(...codes)=>codes.map(code=>({code,name:code}));
 const refs={categories:[{code:'C',name:'Dental'}],suppliers:[{code:'S',name:'VITA'}],colors:rows('A1','A2'),sizes:rows('M'),units:rows('pc')};
 const f={dir,drive,writes:[],catalog:[],variants:[],refs};
 const client={
  login:async()=> 'super-secret-token',refs:async()=>refs,
  products:async()=>f.catalog,product:async(token,id)=>({...f.catalog.find(p=>p.id===id),variants:f.variants}),
  barcode:async()=> 'OY-D-A-00006',
  createProduct:async(token,p)=>{
    const id='live-id';
    f.writes.push(['product',p]);
    if(f.uncertain)throw Object.assign(Error('check'),{uncertain:true});
    f.catalog.push({...p,id,variants:f.variants});return id;
  },
  createVariant:async(token,v)=>{
    if(v.barCode===f.blocked)throw Error('rejected');
    const id='live-'+v.barCode;
    f.writes.push(['variant',v]);f.variants.push({...v,id});return id;
  },
  upload:async(token,id,variant,file,bytes)=>{assert.deepEqual(bytes,image);f.writes.push(['photo',id,variant,file])}
 };
 f.start=()=>{f.app?.shutdown();f.app=makeWarehouse(dir,undefined,{oyudent:client,pickTransfer:async()=>drive})};
 f.start();
 f.login=async()=>{f.session=(await f.app.act('wh.login',{username:'admin',password:'super-secret-password'})).session};
 f.current=()=>f.app.state().records[0];
 f.preview=(productId='')=>f.app.act('wh.preview',{session:f.session,id:f.current().id,revision:f.current().revision,productId});
 f.commit=(p,extras={})=>f.app.act('wh.register',{session:f.session,key:p.key,confirmed:true,...extras});
 t.after(()=>{f.app.shutdown();rmSync(dir,{recursive:true,force:true})});
 return f;
}
test('Variant drafts preserve leading zeros, references and attached photos. No inventory or credentials in learning data',async t=>{
 const f=fixture(t);
 const photo=await f.app.upload('image/png',image);
 const first={...draft.variants[0],photoFile:photo.file,stock:42,lot:'SECRET-LOT',invoicePrice:30};
 await f.app.act('approve',{...draft,confirmed:true,variants:[first,draft.variants[1]],photoFiles:[photo.file]});
 f.start();
 const r=f.current();
 assert.equal(r.barcode,'000127');assert.equal(r.variants[1].barCode,'000128');
 assert.equal(r.variants[0].photoFile,photo.file);
 assert.equal(r.variantRequests.length,2);assert.match(r.variantRequests[1],/000128/);
 assert.match(requestText(r),/Өнгө · A1/);assert.match(requestText(r,r.variants[1]),/Баркод · 000128/);
 const csv=readFileSync(join(f.dir,'Approved.csv'),'utf8');
 assert.equal(csv.trim().split('\r\n').length,3);assert.ok(csv.includes('"000128"'));
 const jsonl=readFileSync(join(f.dir,'Approved-training.jsonl'),'utf8');
 assert.equal(jsonl.trim().split('\n').length,1);assert.doesNotMatch(jsonl,/000127|SECRET-LOT/);
 for(const photos of [true,false]){
   const out=await f.app.act('transferOut',{photos});
   const data=JSON.parse(readFileSync(join(out.path,'Learning.json'),'utf8'));
   assert.equal(data.records[0].variants[0].photoFile,photos?photo.file:'');
   assert.equal(data.records[0].variants[1].colorCode,'A2');
   assert.doesNotMatch(JSON.stringify(data),/SECRET-LOT|invoicePrice|warehouseStock/);
 }
 assert.equal(f.writes.length,0);
});
test('Invalid variant data, duplicate barcodes and unowned photos are rejected. Legacy products still open',async t=>{
 const f=fixture(t);
 for(const variants of [[],[{barCode:'00a'},{barCode:' 00A '}],[{photoFile:'../evil'}],[{photoFile:'0'.repeat(64)+'.png'}],[{barCode:123}]]){
   await assert.rejects(f.app.act('save',{...draft,variants}));
 }
 await f.app.act('save',{title:'Original',barcode:'000128'});
 await assert.rejects(f.app.act('save',draft),/already saved/);
 assert.equal(f.current().barcode,'000128');
 assert.equal(generatedCode('OY-D-A-00004',['OY-D-A-00020']),'OY-D-A-00021');
});
test('Offline product export requires no login and the assistant cannot prepare or post stock receipts',async t=>{
 const f=fixture(t);
 await f.app.act('save',draft);
 const {files}=await f.app.act('wh.productsFile',f.current());
 assert.deepEqual(files.map(file=>file.name),['oyudent-products.xlsx']);
 await f.login();
 for(const action of ['wh.prepareReceipt','wh.receive','wh.invoiceFile']){
  await assert.rejects(f.app.act(action,{session:f.session,confirmed:true}),/Unknown warehouse action/);
 }
 assert.deepEqual(f.writes,[]);
});
test('A reviewed new product uses exact reference codes and generated barcodes',async t=>{
 const f=fixture(t);
 const photo=await f.app.upload('image/png',image);
 await f.app.act('save',{...draft,photoFiles:[photo.file],variants:draft.variants.map(v=>({...v,photoFile:photo.file,barCode:''}))});
 await assert.rejects(f.preview(),/нэвтэрнэ/);
 await f.login();
 const p=await f.preview();
 assert.equal(p.product.supplierCode,'S');assert.equal(p.product.categoryCode,'C');
 assert.deepEqual(p.variants.map(v=>v.barCode),['OY-D-A-00007','OY-D-A-00008']);
 assert.deepEqual(f.writes,[]);
 await assert.rejects(f.commit(p,{confirmed:'true'}));
 assert.deepEqual(f.writes,[]);
 assert.deepEqual(await f.commit(p),{id:'live-id',warnings:[]});
 assert.deepEqual(f.writes.map(w=>w[0]),['product','photo','variant','photo','variant','photo']);
 assert.equal(f.current().barcode,'OY-D-A-00007');
 assert.equal(f.current().approved,null);
 assert.equal(f.app.state().inventory.links[f.current().id].complete,true);
 await assert.rejects(f.commit(p));await assert.rejects(f.preview());
 const files=await f.app.act('wh.productsFile',f.current());
 assert.deepEqual(files.files.map(file=>file.name),['oyudent-products.xlsx','oyudent-images.zip']);
 for(const name of readdirSync(f.dir).filter(n=>n.endsWith('.json'))){
  const content=readFileSync(join(f.dir,name),'utf8');
  assert.doesNotMatch(content,/super-secret/);assert.ok(!content.includes(f.session));
 }
});
test('Stale registration, duplicate catalog product, unknown reference and cross-product barcode are refused',async t=>{
 const f=fixture(t);await f.login();await f.app.act('save',draft);
 const p=await f.preview();
 await f.app.act('save',{...f.current(),title:'Edited'});
 await assert.rejects(f.commit(p));
 f.catalog=[{id:'other',code:draft.ref,variants:[]}];await assert.rejects(f.preview(),/бүртгэлтэй/);
 f.catalog=[{id:'other',code:'other',variants:[{barCode:'000128'}]}];await assert.rejects(f.preview(),/Баркод/);
 f.catalog=[];f.refs.colors=[];await assert.rejects(f.preview(),/Өнгө/);
 assert.deepEqual(f.writes,[]);
});
test('Partial failure and restart reuse the exact existing product and skip the already posted variant',async t=>{
 const f=fixture(t);await f.login();await f.app.act('save',draft);
 f.blocked='000128';
 await assert.rejects(f.commit(await f.preview()),/rejected/);
 assert.deepEqual(f.writes.map(x=>x[0]),['product','variant']);
 f.start();await f.login();
 await assert.rejects(f.preview());
 const plan=await f.preview('live-id');
 assert.equal(plan.variants[0].existingId,'live-000127');
 f.blocked=null;await f.commit(plan);
 assert.deepEqual(f.writes.map(x=>x[0]),['product','variant','variant']);
 assert.equal(f.writes[2][1].productId,'live-id');
});
test('Unknown result blocks repeat new product creation, even after restart',async t=>{
 const f=fixture(t);await f.login();await f.app.act('save',draft);
 f.uncertain=true;
 await assert.rejects(f.commit(await f.preview()),/check/);
 f.start();await f.login();await assert.rejects(f.preview(),/баталгаажаагүй/);
 assert.equal(f.writes.length,1);
});

test('Variant controls keep codes as text, escape photo and barcode labels and find secondary barcodes',async()=>{
  const priorDocument=globalThis.document, priorWindow=globalThis.window;
  globalThis.document={querySelector:()=>null};
  globalThis.window={addEventListener(){}};
  try{
    const {variantMarkup,searchCatalog}=await import('../public/variants.js');
    const {queue}=await import('../public/library.js');
    const row=variantMarkup({...draft.variants[0],weight:'"><script>bad()</script>'},0,2);
    assert.match(row,/name="barcode"/);
    assert.match(row,/value="000127"/);
    assert.doesNotMatch(row,/<script>/);
    assert.match(row,/data-variant="photoFile"/);
    assert.equal(searchCatalog([{...draft,name:draft.title}],'ceramic 000128').length,1);
    assert.equal(queue([draft],{query:'A2 000128'}).visible.length,1);
    assert.equal(queue([draft],{query:'A3'}).visible.length,0);
  }finally{
    if(priorDocument)globalThis.document=priorDocument;else delete globalThis.document;
    if(priorWindow)globalThis.window=priorWindow;else delete globalThis.window;
  }
});
