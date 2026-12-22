import {$,api,ask,esc,notice,popup,modal,getForm} from './common.js';
import {qualityChecks} from './quality.js';
const clean=s=>String(s??'').normalize('NFKC').trim().toLowerCase();
const hasPhoto=item=>!!item.photos?.length;
const collate=new Intl.Collator('en',{numeric:true,sensitivity:'base'});
const warningCache=new WeakMap();
function warnings(item){
 if(!warningCache.has(item))warningCache.set(item,qualityChecks(item));
 return warningCache.get(item);
}
export function queue(records,{filter='all',brand='',query='',sort='new'}={}){
 const matches={all:()=>true,draft:r=>!r.approved,photo:r=>!hasPhoto(r),flag:r=>warnings(r).length>0,done:r=>!!r.approved};
 const words=clean(query).split(/\s+/).filter(Boolean);
 const items=records.filter(r=>{
   if(brand&&clean(r.brand)!==clean(brand))return false;
   if(!words.length)return true;
   const haystack=clean([r.title,r.mnName,r.brand,r.ref,r.barcode,r.category,r.packaging,r.dimensions,...(r.variants||[]).flatMap(v=>[v.barCode,v.colorCode,v.unitCode,v.sizeCode,v.weight]),r.source,r.en,r.mn].join(' '));
   return words.every(word=>haystack.includes(word));
 });
 const counts=Object.fromEntries(Object.entries(matches).map(([key,fn])=>[key,items.filter(fn).length]));
 const visible=items.filter(matches[filter]||matches.all);
 if(sort==='az')visible.sort((a,b)=>collate.compare(a.title,b.title));
 if(sort==='brand')visible.sort((a,b)=>collate.compare(a.brand,b.brand)||collate.compare(a.title,b.title));
 if(sort==='old')visible.reverse();
 return {counts,visible};
}
export function openDraft(records,selected){
 const rows=queue(records).visible;
 const i=rows.findIndex(r=>r.id===selected?.id);
 return [...rows.slice(i+1),...rows.slice(0,Math.max(0,i))].find(r=>!r.approved&&r.id!==selected?.id);
}
export async function glossary(){
 popup('Dental glossary','<p>Loading your terms…</p>');
 const busyState=$('#modal p');
 let terms;
 try{terms=await api('terms')}catch(e){if(busyState.isConnected)busyState.textContent=e.message;return}
 if(!busyState.isConnected||!modal.open)return;
 function show(message=''){
   popup('Dental glossary',`<p>These English phrases guide new Mongolian drafts and brand imports. Approved descriptions stay unchanged.</p>
   <form id="termForm" class="stack">
     <div class="grid"><label>English<input name="en" maxlength="80" placeholder="glass mixing tray" required></label><label>Монгол<input name="mn" maxlength="120" placeholder="шилэн хавтан" required></label></div>
     <div class="row between"><span id="termMsg" role="status">${esc(message)}</span><div class="row"><button type="button" id="termReset" hidden>Cancel edit</button><button class="primary">Save term</button></div></div>
   </form><div id="termRows"></div>`);
   const f=$('#termForm'),box=$('#termRows');
   let previous='';
   box.innerHTML=terms.map((term,i)=>`<div class="termRow"><span>${esc(term.en)}</span><span lang="mn">${esc(term.mn)}</span><button data-edit="${i}" aria-label="Edit ${esc(term.en)}">${icon('pencil',15)}</button><button data-remove="${i}" aria-label="Remove ${esc(term.en)}">${icon('x',15)}</button></div>`).join('')||'<p>No custom terms yet.</p>';
   const change=async(action,body)=>{
     if(f.dataset.pending)return;f.dataset.pending='1';
     const error=$('#modalError');error.textContent='';
     try{terms=await api(action,body);if(f.isConnected&&modal.open)show(action==='saveTerm'?'Term saved.':'Term removed.')}
     catch(e){error.textContent=e.message}
     finally{delete f.dataset.pending}
   };
   f.onsubmit=e=>{e.preventDefault();change('saveTerm',{...getForm('#termForm'),previous})};
   $('#termReset').onclick=()=>{if(!f.dataset.pending)show()};
   box.querySelectorAll('[data-edit]').forEach(btn=>btn.onclick=()=>{
     if(f.dataset.pending)return;
     const t=terms[Number(btn.dataset.edit)];previous=t.en;
     f.elements.en.value=t.en;f.elements.mn.value=t.mn;
     $('#termReset').hidden=false;$('#termMsg').textContent='Editing term';f.elements.mn.focus();
   });
   box.querySelectorAll('[data-remove]').forEach(btn=>btn.onclick=async()=>{
     const t=terms[Number(btn.dataset.remove)];
     if(await ask('Remove “'+t.en+'” from your glossary?'))change('removeTerm',{en:t.en});
   });
 }
 show();
}
