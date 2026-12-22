import test from 'node:test';
import assert from 'node:assert/strict';
import {installationRequest,mountInstaller,pcMode,warehouseOrigin} from '../public/pc.js';
import {insideBrowser,pickSource} from '../public/source.js';

const supported={gpu:'NVIDIA GeForce RTX 3060 Laptop GPU',eligible:true,ai:false,internet:false,reason:''};

test('PC mode requires reported hardware support and explicit settings',()=>{
 const missing=pcMode();
 assert.equal(missing.ai,false);
 assert.equal(missing.internet,false);
 assert.match(missing.reason,/RTX 3060/);
 const under=pcMode({...supported,ai:true,gpu:'RTX 3050',eligible:false,reason:'3060 required'});
 assert.equal(under.gpu,'RTX 3050');
 assert.equal(under.reason,'3060 required');
 assert.equal(under.ai,false);
 assert.equal(pcMode({...supported,eligible:'true',ai:true}).ai,false);
 assert.equal(pcMode({...supported,ai:'true'}).ai,false);
 assert.equal(pcMode({...supported,internet:'true'}).internet,false);
 for(const ai of [false,true])for(const internet of [false,true]){
   const mode={...supported,ai,internet};
   assert.deepEqual(pcMode(mode),mode);
 }
});

test('Warehouse desktop parent is restricted to loopback origins',()=>{
 for(const referrer of ['','data:text/html,x','https://127.0.0.1.example/',
    'http://foo@localhost','https://supplier.example/','file://localhost/app']){
   assert.equal(warehouseOrigin(referrer),'');
 }
 for(const origin of ['http://127.0.0.1:8781','http://localhost','https://[::1]:4443']){
   assert.equal(warehouseOrigin(origin+'/products?branch=123'),origin);
 }
});

test('The embedded editor never sends source requests to the outer WebView or opens links offline',async t=>{
 const calls=[];
 globalThis.window={parent:{},chrome:{webview:{postMessage(){assert.fail()}}},open:(...args)=>calls.push(args)};
 globalThis.document={body:{dataset:{internet:'off'}}};
 t.after(()=>{delete globalThis.window;delete globalThis.document});
 assert.equal(insideBrowser(),false);
 await assert.rejects(pickSource('https://supplier.com'),/Internet/);
 assert.equal(calls.length,0);
 document.body.dataset.internet='on';
 await pickSource('https://supplier.com');
 assert.deepEqual(calls,[['https://supplier.com/','_blank','noopener,noreferrer']]);
});

test('Learning keeps local corrections and transfers usable with AI and internet off',async t=>{
 const original=globalThis.fetch;
 t.after(()=>{globalThis.fetch=original;delete globalThis.document;delete globalThis.window});
 const nodes=new Map();
 function get(id){
   if(!nodes.has(id))nodes.set(id,{isConnected:true,addEventListener(){},showModal(){this.open=true}});
   return nodes.get(id);
 }
 globalThis.window={addEventListener(){}};
 globalThis.document={querySelector:get};
 const result={pc:supported,model:{versions:[]},training:{},evaluation:{runs:[]},corrections:[],transfer:true,githubData:true,sync:{enabled:true}};
 const actions=[];
 globalThis.fetch=async(url,options)=>{
   actions.push(JSON.parse(options.body).action);
   return {ok:true,json:()=>result};
 };
 const {showLearning}=await import('../public/learning.js');
 await showLearning({refresh:async()=>{}});
 const root=get('.lr');
 const click=lrn=>root.onclick({target:{closest:()=>({dataset:{lrn}})}});
 assert.match(root.innerHTML,/Correction history/);
 assert.doesNotMatch(root.innerHTML,/Active translator|tab:train|tab:versions|tab:compare/);
 await click('tab:transfer');
 assert.match(root.innerHTML,/transferOut/);
 assert.match(root.innerHTML,/transferPreview/);
 assert.doesNotMatch(root.innerHTML,/GitHub|Automatic sync|Open Models/);
 await click('train');await click('githubPreview');await click('setSync');
 assert.deepEqual(actions,['learning']);
});

test('Qwen3 setup requires a supported PC, both switches, a valid size and separate confirmation',async()=>{
 const mode={...supported,ai:true,internet:true};
 const installer={available:true,running:false,size:'4b'};
 for(const key of ['ai','internet','eligible']){
   assert.equal(installationRequest({...mode,[key]:false},installer,'4b',true),null);
 }
 assert.equal(installationRequest(mode,{...installer,running:true},'4b',true),null);
 assert.equal(installationRequest(mode,{...installer,available:false},'4b',true),null);
 assert.equal(installationRequest(mode,installer,'4b','true'),null);
 assert.equal(installationRequest(mode,installer,'unknown',true),null);

 const calls=[],nodes={};
 const host={isConnected:true,querySelector(id){return nodes[id]??={value:'4b'}}};
 const panel={host,mode,installer,notice:assert.fail,start:request=>calls.push(request),cancel:()=>calls.push('cancel')};
 mountInstaller({...panel,mode:{...mode,internet:false}});
 assert.match(host.innerHTML,/Turn on Интернэт/);
 assert.doesNotMatch(host.innerHTML,/installTranslator/);
 mountInstaller(panel);
 assert.match(host.innerHTML,/2\.5 GB/);
 assert.match(host.innerHTML,/5\.03 GB/);
 assert.match(host.innerHTML,/Hugging Face/);
 const accept=nodes['#installConfirm'],select=nodes['#installSize'],start=nodes['#installTranslator'];
 assert.equal(start.disabled,true);
 accept.checked=true;accept.onchange();
 assert.equal(start.disabled,false);
 select.value='8b';select.onchange();
 assert.equal(start.disabled,true);
 await start.onclick();
 assert.deepEqual(calls,[]);
 accept.checked=true;accept.onchange();
 await start.onclick();
 assert.deepEqual(calls,[{size:'8b',confirmed:true}]);
 mountInstaller({...panel,installer:{...installer,running:true,message:'Downloading…'}});
 assert.match(host.innerHTML,/Cancel setup/);
 assert.equal(nodes['#installStatus'].textContent,'Downloading…');
 await nodes['#cancelInstall'].onclick();
 assert.equal(calls[1],'cancel');
});

test('Embedded confirmations escape product text and resolve only on explicit acceptance',async t=>{
 const controls=[{},{}];
 let removed=0;
 const dialog={setAttribute(){},querySelectorAll(){return controls},showModal(){},
   close(value){this.returnValue=value;this.onclose()},remove(){removed++}};
 globalThis.window={parent:{},addEventListener(){}};
 globalThis.document={querySelector(){},createElement:()=>dialog,body:{append(){}}};
 t.after(()=>{delete globalThis.window;delete globalThis.document});
 const {ask}=await import('../public/common.js');
 const cancelled=ask('Remove <product>?');
 assert.match(dialog.innerHTML,/&lt;product&gt;/);
 assert.equal(await ask('Duplicate?'),false);
 controls[0].onclick();
 assert.equal(await cancelled,false);
 const accepted=ask('Confirm?');
 controls[1].onclick();
 assert.equal(await accepted,true);
 assert.equal(removed,2);
});
