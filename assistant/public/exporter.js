import { $, api, busy, esc, modal, notice, popup } from './common.js';

const groupName=s=>String(s||'').trim().normalize('NFC').replace(/\s+/g,' ');
const key=s=>groupName(s).toLowerCase();
const count=(n,what)=>n+' '+what+(n===1?'':'s');
const icon='<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linejoin="round" aria-hidden="true"><path d="M3 7V4h7l2 3h9v13H3V7Zm0 3h18"/></svg>';

// Reveal only the latest folder authorized by this server session. No path
// from the page or previous app launches can be passed to Explorer.
let latest=null,openAfter=true;
function displayLatest(focus=false){
 const out=modal.querySelector('[data-ex-output]');
 if(!out||!modal.open||!latest)return;
 const r=latest;
 out.innerHTML=`<b>${focus?'Export complete':'Last export'} · ${count(r.products,'product')} · ${count(r.brands,'brand')} · ${count(r.photos,'photo')}</b>
   <small>${esc(r.path)}</small>
   ${r.missing?'<p>'+count(r.missing,'stored photo')+' unavailable. Check the product folders.</p>':''}
   <button type="button" class="primary" data-ex-open ${r.opening?'disabled':''}>${icon}${r.opening?'Opening…':'Open folder'}</button>
   ${r.warning?'<p role="alert">'+esc(r.warning)+'</p>':''}`;
 const open=out.querySelector('button');
 open.onclick=()=>reveal(r);
 out.hidden=false;
 if(focus)open.focus();
}
async function reveal(r){
 if(r!==latest||r.opening)return;
 r.opening=true;
 r.warning='';
 displayLatest();
 try{await api('openExport',{token:r.token})}
 catch{
   r.warning='Export saved. Warehouse could not open the folder. Check the path above or try again.';
   if(!modal.open||!modal.querySelector('[data-ex-output]'))notice(r.warning);
 }finally{
   r.opening=false;
   if(latest===r)displayLatest(true);
 }
}

// This action always uses approved records in the active local workspace.
// The separate brand and draft filters apply only to product folders.
export function trainingFiles({approved,train,eval:holdout},folder){
 const total=Number(approved)||0;
 return `<section class="dataset" aria-labelledby="dataset-title">
   <h3 id="dataset-title">AI сургалтын өгөгдөл <span>JSONL</span></h3>
   <p>${total?`Баталсан ${total} бараа · Сургалт ${Number(train)||0} · Шалгалт ${Number(holdout)||0}`:
     'Барааны эх бичвэр, хоёр хэлний тайлбарыг шалгаад «AI сургалтад батлах» сонголтыг идэвхжүүлж хадгална уу.'}</p>
   <div class="row">
     <button id="dataset-export" type="button" class="primary" ${total?'':'disabled'}>Сургалтын файл экспортлох</button>
     <button id="dataset-open" type="button">Хавтас нээх</button>
   </div>
   <div id="dataset-status" role="status"></div>
   <details><summary>Файлууд ба хадгалах байршил</summary>
     <p>Бүх баталсан барааг энэ компьютер дээр хадгална. Экспорт хийхэд тухайн файлууд шинэчлэгдэнэ.</p>
     <ul><li><code>Approved-training.jsonl</code> · Бүх жишээ</li>
       <li><code>Unsloth-train.jsonl</code> · Сургалт</li>
       <li><code>Unsloth-eval.jsonl</code> · Шалгалт</li>
       <li><code>Approved.csv</code> · <code>Approved.json</code> · Барааны бүртгэл</li></ul>
     ${folder?'<code class="dataset-path">'+esc(folder)+'</code>':''}
   </details>
 </section>`;
}

export function bindTrainingFiles(){
 const save=$('#dataset-export'),open=$('#dataset-open'),out=$('#dataset-status');
 let pending=false;
 async function run(action){
   if(pending||!out.isConnected||(action==='export'&&save.disabled))return;
   pending=true;
   const enabled=!save.disabled;
   save.disabled=open.disabled=true;
   out.textContent=action==='export'?'Файлуудыг шинэчилж байна…':'Хавтас нээж байна…';
   try{
     await api(action);
     out.textContent=action==='export'?'JSONL, CSV, JSON файлуудыг шинэчиллээ. Хавтас нээж шалгана уу.':'';
   }catch(e){out.textContent=e.message}
   finally{save.disabled=!enabled;open.disabled=false;pending=false}
 }
 save.onclick=()=>run('export');
 open.onclick=()=>run('folder');
}

export function showExport(data){
 const records=data.records||[];
 const known=new Map();
 for(const r of records)known.set(key(r.brand),groupName(r.brand));
 const brands=[...known.values()].sort((a,b)=>a.localeCompare(b));
 const labels=brands.map((s,i)=>`<option value="${i}">${esc(s?key(s)==='unbranded'?s+' (brand)':s:'Unbranded')}</option>`).join('');
 popup('Файл экспортлох',`
 ${trainingFiles({...data.stats,approved:records.filter(r=>r.approved).length},data.folder)}
 <h3>Барааны файл</h3>
 <div class="ex-panel">
   <p>Брэнд тус бүрээр шинэ хавтас үүсгэж зураг, монгол болон англи тайлбар, барааны мэдээллийг хадгална.</p>
   <label>Брэнд<select data-ex-brand><option value="all">Бүх брэнд</option>${labels}</select></label>
   <label class="check"><input type="checkbox" data-ex-drafts>Батлаагүй нооргийг оруулах</label>
   <div class="ex-count" role="status"><strong></strong><small></small></div>
   <div class="ex-location">
    <div>${icon}<span><b>Хадгалах байршил</b><small data-ex-path>Шинэ хавтас үүсгэх байршлыг сонгоно уу.</small></span></div>
    <button type="button" data-ex-pick>Хавтас сонгох</button>
   </div>
   <label class="check"><input type="checkbox" data-ex-auto>Экспортын дараа хавтас нээх</label>
   <button type="button" class="primary" data-ex-run disabled>Барааны файл экспортлох</button>
   <div data-ex-output role="status" hidden></div>
 </div>`);
 const root=modal.querySelector('.ex-panel');
 const field=name=>root.querySelector('[data-ex-'+name+']');
 const brand=field('brand'),drafts=field('drafts'),pick=field('pick'),run=field('run'),auto=field('auto');
 auto.checked=openAfter;
 auto.onchange=()=>{openAfter=auto.checked};
 const active=()=>root.isConnected&&modal.open;
 let choice=null,locked=false;
 const filter=()=>brand.value==='all'?null:brands[Number(brand.value)];
 function update(){
   const selected=filter();
   const eligible=records.filter(r=>(selected===null||key(r.brand)===key(selected))&&(r.approved||drafts.checked));
   const images=eligible.reduce((n,r)=>n+(r.photos?.length||0),0);
   const pending=eligible.filter(r=>!r.approved).length;
   root.querySelector('.ex-count strong').textContent=eligible.length+' бараа · '+images+' зураг';
   root.querySelector('.ex-count small').textContent=eligible.length?
     (pending?pending+' ноорог сонгогдсон. Хуваалцахын өмнө шалгана уу.':'Зөвхөн баталсан барааг оруулна.'):
     (drafts.checked?'Энэ брэндийн бараа олдсонгүй.':'Баталсан бараа алга. Өөр брэнд сонгох эсвэл ноорог оруулна уу.');
   root.querySelector('.ex-count').classList.toggle('ex-pending',!!pending);
   run.disabled=locked||!choice||!eligible.length;
   pick.disabled=locked;brand.disabled=locked;drafts.disabled=locked;auto.disabled=locked;
 }
 brand.onchange=drafts.onchange=()=>{displayLatest();update()};
 pick.onclick=async()=>{
   if(locked||!active())return;
   locked=true;update();
   await busy(pick,'Choosing…',async()=>{
     const result=await api('pickFolder');
     if(!active()||result.cancelled)return;
     choice=result;field('path').textContent=result.path;displayLatest();
   });
   locked=false;update();
   if(choice)pick.textContent='Хавтас солих';
 };
 run.onclick=async()=>{
   if(locked||!active()||!choice||run.disabled)return;
   const openOnSuccess=auto.checked;
   locked=true;update();displayLatest();
   await busy(run,'Saving product folders…',async()=>{
     const r=await api('exportFolder',{token:choice.token,includeDrafts:drafts.checked,brand:filter()});
     latest=r;
     if(!active())notice('Saved '+count(r.products,'product')+' in '+r.path);
     if(openOnSuccess)await reveal(r);
     else displayLatest(true);
   });
   locked=false;update();
 };
 bindTrainingFiles();
 update();displayLatest();
}
