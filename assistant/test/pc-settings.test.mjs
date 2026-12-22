import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,writeFileSync,readFileSync,rmSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {makeWarehouse} from '../warehouse.mjs';
import {eligibleGPU,parseGPU,cudaDevice} from '../gpu.mjs';

const supported='NVIDIA GeForce RTX 3060 Laptop GPU';
const item={title:'Glass tray',ref:'AB-1',source:'Glass tray for mixing.'};
const approved={en:'Glass mixing tray',mn:'Шилэн зуурах хавтан.',mnName:'Шилэн хавтан'};
const off={ai:false,internet:false};
function rig(t){
  const dir=mkdtempSync(join(tmpdir(),'warehouse-pc-'));
  const calls=[];
  const unexpected=async()=>{calls.push('UNEXPECTED');throw Error('Unexpected model or internet call.')};
  const control={resume:()=>calls.push('start'),pause:()=>calls.push('stop')};
  const apps=[];
  t.after(()=>{for(const app of apps)app.shutdown();rmSync(dir,{recursive:true,force:true})});
  function open(name=supported,{call=unexpected,...deps}={}){
    const gpu=name?{name,total:6144,free:4900,driver:'test'}:null;
    const app=makeWarehouse(dir,call,{
      pc:{probe:()=>({gpu,vulkan:!!gpu})},control,read:unexpected,search:unexpected,
      github:{latest:unexpected,downloadLearning:unexpected,uploadLearning:unexpected},
      oyudent:{login:unexpected},...deps
    });
    apps.push(app);
    return app;
  }
  return {dir,calls,open};
}

test('Only GeForce RTX 3060-tier or later 60+ cards qualify, including laptops and Ti/Super',()=>{
  for(const card of ['3060','3060 Laptop GPU','3060 Ti','3070','3080 Ti','3090','4060','4070 Ti SUPER','4080 SUPER','4090','5060','5070 Ti','5080','5090'])
    assert.equal(eligibleGPU('NVIDIA GeForce RTX '+card),true,card);
  for(const card of ['','NVIDIA GeForce GTX 1660','NVIDIA GeForce RTX 2080 Ti','NVIDIA GeForce RTX 3050 Ti Laptop GPU','NVIDIA GeForce RTX 4050','NVIDIA GeForce RTX 5050','NVIDIA RTX A6000','AMD Radeon RX 7900','NVIDIA GeForce RTX 30600'])
    assert.equal(eligibleGPU(card),false,card);
  const cards=parseGPU('NVIDIA GeForce RTX 3050, 8192, 8100, test\n'+supported+', 6144, 2000, test');
  assert.equal(cards[0].name,supported);
  const uuid='GPU-12345678-1234-4321-8765-123456789012';
  const [gpu]=parseGPU(supported+', 6144, 4000, test, '+uuid);
  assert.deepEqual(cudaDevice(gpu),{CUDA_VISIBLE_DEVICES:uuid});
  assert.deepEqual(cudaDevice({...cards[1],uuid}),{});
  assert.deepEqual(cudaDevice({...gpu,uuid:'0,1'}),{});
});

test('Unsupported PCs retain manual tools and approved text without attempting inference or network',async t=>{
  const {calls,open}=rig(t);
  const app=open('');
  const pc=app.state().pc;
  assert.equal(pc.ai,false);assert.equal(pc.internet,false);assert.equal(pc.eligible,false);
  assert.match(pc.reason,/3060/);
  await assert.rejects(app.act('pcSettings',{ai:true,internet:true,eligible:true,gpu:supported}),/3060/);
  assert.deepEqual(app.state().pc,pc);
  await app.act('approve',{...item,...approved,confirmed:true});
  assert.deepEqual(await app.act('translate',item),approved);
  await assert.rejects(app.act('translate',{...item,fresh:true}),/3060/);
  assert.deepEqual(await app.act('model'),{online:false});
  assert.equal((await app.act('learning')).approved,1);
  assert.deepEqual(await app.act('export'),{ok:true});
  assert.deepEqual(calls,[]);
});

test('Local AI requires opt-in, persists on this PC, and clears the previous model on disable',async t=>{
  const {open,dir,calls}=rig(t);
  const pcDir=join(dir,'device-1');
  const response=async route=>{
    calls.push(route);
    if(route==='/models')return {data:[{id:'studio'}]};
    return {choices:[{message:{content:JSON.stringify(approved)}}]};
  };
  const app=open(supported,{pcDir,call:response,client:()=>response});
  assert.deepEqual(app.state().pc,{...off,eligible:true,gpu:supported,reason:''});
  await assert.rejects(app.act('pcSettings',{ai:'false',internet:true}));
  for(const a of ['train','evaluate','useAdapter','connectStudio','modelRollback','disconnectStudio','translate'])
    await assert.rejects(app.act(a,item),/AI/);
  assert.deepEqual(calls,[]);
  const enabled=await app.act('pcSettings',{ai:true,internet:false});
  assert.deepEqual(enabled,{...off,ai:true,eligible:true,gpu:supported,reason:''});
  assert.deepEqual(calls,['start']);
  await app.act('connectStudio',{port:8000});
  assert.equal(app.state().model,'studio');
  assert.deepEqual(await app.act('translate',item),approved);
  await assert.rejects(app.act('search',{query:'item'}),/Интернэт/);
  await app.act('pcSettings',off);
  assert.notEqual(app.state().model,'studio');
  assert.equal((await app.act('learning')).model.previous,'');
  assert.deepEqual(calls,['start','/models','/chat/completions','stop']);
  await app.act('pcSettings',{ai:true,internet:false});
  app.shutdown();
  assert.equal(open(supported,{pcDir}).state().pc.ai,true);
  assert.equal(calls.at(-1),'start');
  assert.equal(open(supported,{pcDir:join(dir,'device-2')}).state().pc.ai,false);
  const invalid=open('NVIDIA GeForce RTX 4050',{pcDir});
  assert.equal(invalid.state().pc.ai,false);
  assert.equal(JSON.parse(readFileSync(join(pcDir,'PC-settings.json'))).ai,false);
  assert.equal(calls.filter(c=>c==='start').length,3);
});

test('Offline blocks remote actions and background sync, even with an old saved sync preference',async t=>{
  t.mock.timers.enable({apis:['setInterval','setTimeout']});
  const {open,dir,calls}=rig(t);
  writeFileSync(join(dir,'Sync.json'),JSON.stringify({enabled:true,commit:'existing'}));
  const app=open();
  t.mock.timers.tick(200000);
  for(const action of ['search','inspect','readProduct','readCatalogue','productSearch','configureSearch','beginImport',
    'runAgent','onlineDetails','getPhotos','discover','prepareBase','githubOut','githubPreview','syncNow','setSync',
    'wh.login','wh.catalog','wh.barcode','wh.refs','wh.preview','wh.register'])
    await assert.rejects(app.act(action,{enabled:true,confirmed:true}),/Интернэт/,action);
  await assert.rejects(app.search('glass'),/Интернэт/);
  await app.act('setSync',{enabled:false,confirmed:true});
  assert.equal((await app.act('syncStatus')).enabled,false);
  assert.deepEqual(await app.act('wh.logout'),{ok:true});
  assert.deepEqual(calls,[]);
});

test('Internet can run independently, and OFF waits for any active requests to finish',async t=>{
  const {open,calls}=rig(t);
  const gate=Promise.withResolvers();
  const app=open('',{search:(q,mode)=>{calls.push([q,mode]);return gate.promise}});
  await app.act('pcSettings',{ai:false,internet:true});
  const req=app.act('search',{query:'glass'});
  await assert.rejects(app.act('pcSettings',off));
  assert.equal(app.state().pc.internet,true);
  gate.resolve([]);
  await req;
  await app.act('pcSettings',off);
  await assert.rejects(app.act('search',{query:'glass'}),/Интернэт/);
  assert.deepEqual(calls,[['glass','warehouse']]);
});

test('Training gets the server offline flag even if the client requests downloads',async t=>{
  const {open}=rig(t);
  let options;
  const trainer={status:()=>({available:true,running:false}),start:value=>{options=value}};
  const app=open(supported,{trainer});
  await app.act('pcSettings',{ai:true,internet:false});
  await app.act('approve',{...item,...approved,confirmed:true});
  await app.act('train',{confirmed:true,size:'4b',offline:false});
  assert.deepEqual(options,{size:'4b',offline:true});
});
