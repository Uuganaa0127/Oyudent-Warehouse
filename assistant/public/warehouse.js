import {$,api,busy,esc,getForm,modal,notice,popup,resultLink,state} from './common.js';
import {mountInstaller,pcMode,warehouseOrigin} from './pc.js';
import {mountBrand} from './brand.js';
import {glossary} from './library.js';
import {googleURL,insideBrowser,pickSource,spellingIssue} from './source.js';
import {cropPhoto} from './crop.js';
import {detectPack} from './pack.js';
import {findProducts} from './search.js';
import {openPDF} from './pdf.js';
import {showExport} from './exporter.js';
import {showLearning} from './learning.js';

const host=warehouseOrigin(document.referrer);
let data,online=false,started=false;
const pc=()=>pcMode(data.pc);
const finish=result=>window.parent.postMessage({type:'oy-tool-result',result},host);
const refresh=async()=>{data=await state()};
if(host&&window.parent!==window){
  window.addEventListener('message',event=>{
    if(started||event.origin!==host||event.source!==window.parent||event.data?.type!=='product-tool')return;
    started=true;
    run(event.data.tool,event.data.data).catch(error=>popup('Бараа','<p>'+esc(error.message)+'</p>'));
  });
  window.parent.postMessage({type:'oy-tool-ready'},host);
}else{
  $('#brandBar').textContent='Энэ хэрэгслийг Бараа цэснээс нээнэ үү.';
}

async function photoData(file){
  if(file.size>8000000)throw Error('8 МБ хүртэлх зураг сонгоно уу.');
  const image=await new Promise((resolve,reject)=>{
    const reader=new FileReader();
    reader.onload=()=>resolve(reader.result.split(',')[1]);
    reader.onerror=reject;
    reader.readAsDataURL(file);
  });
  return {image,name:file.name};
}

async function savedPhoto(photo){
  if(!/^[a-f0-9]{64}\.(jpg|png|webp)$/.test(photo.file))throw Error('Зураг олдсонгүй.');
  const r=await fetch('/photos/'+photo.file);
  if(!r.ok)throw Error('Зураг олдсонгүй.');
  const blob=await r.blob();
  return photoData(new File([blob],photo.file,{type:blob.type}));
}

async function research(url,title,page,back){
  popup('Барааны мэдээлэл','<p>Барааны мэдээлэл, зураг авч байна…</p>');
  const progress=$('#modal p');
  const current=()=>progress.isConnected&&modal.open;
  const product=await api('readProduct',{url,page});
  if(!current())return;
  const facts={title:(product.title||title||'').slice(0,160),url:product.url,brand:product.brand||'',...pageFacts(product)};
  const warnings=[];
  let photos=[];
  try{photos=(await api('getPhotos',{url:facts.url,scan:product.scan})).photos}catch(e){warnings.push(e.message)}
  if(!current())return;
  if(product.scan){
    try{
      const details=await api('onlineDetails',{url:facts.url,scan:product.scan});
      for(const k of ['title','source','brand','ref','barcode','packaging','dimensions']){
        if(details.data[k])facts[k]=details.data[k];
      }
    }catch(e){warnings.push(e.message)}
  }
  if(!current())return;
  const fields=[['Брэнд',facts.brand],['REF',facts.ref],['Баркод',facts.barcode],['Савлагаа',facts.packaging],['Хэмжээ',facts.dimensions]];
  popup('Барааны мэдээлэл',`<div class="ps-review">
    <h3>${esc(facts.title)}</h3>${resultLink(facts.url)}
    <dl>${fields.filter(([,v])=>v).map(([k,v])=>'<div><dt>'+k+'</dt><dd>'+esc(v)+'</dd></div>').join('')}</dl>
    <p>${esc(facts.source)}</p>
    ${photos.length?`<fieldset><legend>Зураг сонгох</legend><div class="row"><label><input type="radio" name="photo" checked value="">Зураггүй</label>
    ${photos.map((p,i)=>'<label><input type="radio" name="photo" value="'+i+'"><img width="74" height="74" alt="Зураг '+(i+1)+'" src="/photos/'+esc(p.file)+'"></label>').join('')}</div></fieldset>`:''}
    ${warnings.map(text=>'<small>'+esc(text)+'</small>').join('')}
    <div class="row"><button id="searchAgain" type="button">Буцах</button>
    <button class="primary" id="applyProduct">Маягтад оруулах</button></div></div>`);
  $('#searchAgain').onclick=back;
  $('#applyProduct').onclick=e=>busy(e.currentTarget,'Ачаалж байна…',async()=>{
    const choice=$('input[name="photo"]:checked');
    if(choice?.value)Object.assign(facts,await savedPhoto(photos[Number(choice.value)]));
    if(!e.target.isConnected||!modal.open)return;
    finish(facts);
  });
}

async function run(tool,input){
  const result={};
  document.body.dataset.tool=tool;
  if(tool!=='brand')modal.addEventListener('close',()=>{if(!modal.open)finish(result)});
  await refresh();
  document.body.dataset.internet=pc().internet?'on':'off';
  document.body.dataset.ai=pc().ai?'on':'off';
  if(['brand','spell','search'].includes(tool)&&!pc().internet)throw Error('Вэб хайлт унтраалттай байна.');
  let filters={query:input.query||input.title||input.url||'',ref:input.ref,brand:input.brand,size:input.dimensions,packaging:input.packaging};
  const back=()=>findProducts(search,filters);
  const search=(url,title,page,values)=>{
    if(values)filters=values;
    return research(url,title,page,back).catch(e=>{
      if(!modal.open)return;
      popup('Хайлт','<p>'+esc(e.message)+'</p><button id="searchAgain">Хайлт руу буцах</button>');
      $('#searchAgain').onclick=back;
    });
  };
  switch(tool){
    case 'learning':return showLearning({refresh,modelHelp,pc:pc(),folder:data.folder});
    case 'terms':return glossary();
    case 'export':return showExport(data);
    case 'model':
      if(!pc().ai)throw Error(pc().reason||'AI унтраалттай байна.');
      modelHelp();return refreshModel();
    case 'brand':return mountBrand({enabled:true,refresh,initial:data.batch,
      find:term=>findProducts(search,{query:term}),useLink:url=>search(url,''),
      recover:async term=>{
        const page=await pickSource(googleURL(term));
        if(page)return search(page.url,page.title,page);
        notice('Нийлүүлэгчийн бүтээгдэхүүний холбоосыг хуулж оруулна уу.');
      },
      openProduct:id=>finish({id})});
    case 'search':return back();
    case 'spell':{
      if(!input.text?.trim()||input.text.length>1200)throw Error('Монгол тайлбарыг 1–1200 тэмдэгтээр оруулна уу.');
      const field=document.createElement('textarea');
      field.value=input.text;field.name='mn';field.maxLength=5000;
      field.oninput=()=>{result.text=field.value};
      return reviewSpelling(field);
    }
    case 'pdf':
      if(data.pdfAvailable===false)throw Error('PDF уншигч энэ компьютерт суулгаагүй байна.');
      return openPDF({
        add:async photo=>{
          if(result.image)return false;
          Object.assign(result,await savedPhoto(photo));return true;
        },
        appendSource:text=>{result.source=[result.source,text].filter(Boolean).join('\n').slice(0,5000);return true}
      });
    case 'crop':{
      const file=new Blob([Uint8Array.from(atob(input.image),c=>c.charCodeAt(0))]);
      const bitmap=await createImageBitmap(file);
      if(bitmap.width*bitmap.height>40000000){bitmap.close();throw Error('Зураг хэт том байна.')}
      const canvas=document.createElement('canvas');
      canvas.width=bitmap.width;canvas.height=bitmap.height;
      canvas.getContext('2d').drawImage(bitmap,0,0);bitmap.close();
      return cropPhoto({screenshot:canvas.toDataURL(),add:async file=>Object.assign(result,await photoData(file))});
    }
    default:throw Error('Хэрэгсэл олдсонгүй.');
  }
}
function pageFacts(product){
 const description=String(product.description||'').trim();
 const extra=typeof product.packFacts==='string'?product.packFacts.trim():'';
 const compact=v=>v.replace(/\s+/g,' ').trim().toLowerCase();
 const source=extra&&!compact(description).includes(compact(extra))?
   [description,extra].filter(Boolean).join('\n').slice(0,5000):description.slice(0,5000);
 return {source,...detectPack([product.title,description,extra].filter(Boolean).join('\n'))};
}
let installerTimer;
function showInstaller(){
 const host=$('#pcInstaller');
 if(!host||!modal.open)return;
 mountInstaller({host,mode:pc(),installer:data.installer,notice,start:async request=>{
   data.installer=await api('installTranslator',request);
   showInstaller();
   refreshModel();
 },cancel:async()=>{
   data.installer=await api('cancelInstall');
   showInstaller();
   refreshModel();
 }});
 for(const id of ['connect','resetModel','retry','testModel']){
   $('#'+id).disabled=!!data.installer?.running;
 }
}
function followInstallation(){
 if(installerTimer)return;
 installerTimer=setTimeout(async()=>{
   try{
     const status=await api('installer');
     const wasRunning=data.installer?.running;
     data.installer=status;
     if(!status.running){
       notice(status.message||(status.state==='completed'?'Qwen3 installed.':'Setup stopped. Open translator settings.'));
       const latest=await state();
       data.provider=latest.provider;
       data.model=latest.model;
     }
     const out=$('#installStatus');
     if(wasRunning&&status.running&&out)out.textContent=status.message||'Installing…';
     else showInstaller();
   }catch(error){
     const out=$('#installStatus');
     if(out)out.textContent=error.message;
   }finally{
     installerTimer=null;
     refreshModel();
   }
 },2500);
}
async function refreshModel(){
 if(!pc().ai){online=false;return}
 const btn=$('#model');
 if(data.installer?.running){
   online=false;
   btn.classList.remove('connected');
   btn.textContent='Installing Qwen3 '+data.installer.size.toUpperCase()+'…';
   btn.title='View setup progress';
   followInstallation();
   return;
 }
 try{online=!!(await api('model')).online}catch{online=false}
 if(!btn?.isConnected||!pc().ai||data.installer?.running)return;
 btn.classList.toggle('connected',online);
 btn.textContent=online?data.provider:data.installer?.available?'Set up Qwen3':'Connect translator';
 const status=$('#modelStatus');
 if(status)status.textContent=online?'Connected · '+data.provider+' / '+data.model:'No model connected. You can still import photos and edit both languages.';
 btn.title=online?'Translator connected. Click to test or switch model.':'Open local translator settings';
}
function modelHelp(){
 if(!pc().ai)return;
 popup('Local translator',`<p id="modelStatus">${online?'Connected · '+esc(data.provider)+' / '+esc(data.model):'No model connected. You can still import photos and edit both languages.'}</p>
 <section class="modelPanel" id="pcInstaller" hidden></section>
 <div class="modelPanel"><h3>Unsloth Studio</h3>
 <p>Load a local text model in Studio. Use its API port and a key from Settings → API. Connection details stay in this server session.</p>
 <form id="connectForm" class="stack" autocomplete="off">
 <div class="grid"><label>Port<input name="port" type="number" min="1024" max="65535" value="8888" required></label><label>Model ID, if several loaded<input name="modelID" placeholder="Auto-select one"></label></div>
 <label>Local API key<input type="password" name="key" autocomplete="off" placeholder="If required by Studio"></label>
 <div class="row"><button id="connect" class="primary">Connect Studio</button><button id="resetModel" type="button">Use default</button></div>
 </form></div>
 <details><summary>Local model setup</summary><p>Start your installed local translator, then check the connection. If your model is running in Unsloth Studio, enter its local port above.</p></details>
 <p id="hw">Checking GPU…</p>
 <div class="row"><button id="retry">Check connection</button><button id="testModel">Test translation</button></div><p id="testOutput"></p>`);
 showInstaller();
 const hw=$('#hw');
 api('hardware').then(r=>hw.textContent=r.gpu+' · Portable profile · '+r.plan).catch(()=>hw.textContent=pc().gpu);
 async function update(){
   data=await state();await refreshModel();if(hw.isConnected&&modal.open)modelHelp()
 }
 $('#retry').onclick=update;
 $('#connectForm').onsubmit=e=>{
   e.preventDefault();
   const payload=getForm('#connectForm');e.currentTarget.elements.key.value='';
   busy($('#connect'),'Connecting…',async()=>{await api('connectStudio',payload);await update()})
 };
 $('#resetModel').onclick=async()=>{await api('disconnectStudio');await update()};
 $('#testModel').onclick=e=>busy(e.currentTarget,'Testing…',async()=>{
   const out=$('#testOutput');out.textContent='';
   const result=await api('translate',{fresh:true,title:'Glass tray',source:'A glass tray for mixing dental porcelain. Tray width 220 mm.'});
   out.textContent='Test only · '+result.en+' / '+result.mn+' — Check that both descriptions preserve 220 mm. Nothing was saved.';
 })
}

function reviewSpelling(field){
 if(!pc().internet)return;
 const url='https://spellcheck.mn/', original=field.value;
 const [start,end]=field.selectionStart!==field.selectionEnd?[field.selectionStart,field.selectionEnd]:[0,original.length];
 const draft=original.slice(start,end);
 if(!draft.trim()||draft.length>1200){
   notice(draft.trim()?'Select up to 1,200 characters in the field first.':'Enter Mongolian text first.');
   field.focus();return;
 }
 popup(field.name==='mn'?'Монгол тайлбар':'Монгол нэр',`
  <p>Only the text below will go to Spellcheck.mn when you send it. Remove confidential details first.</p>
  <label>Original · ${draft.length} / 1,200<textarea id="spellOriginal" lang="mn" rows="4" readonly></textarea></label>
  <div class="row">
    ${insideBrowser()?'<button class="primary" id="spellSend">Send to Spellcheck.mn</button>':''}
    <button id="spellCopy">Copy &amp; open website</button>
    <a href="${url}" target="_blank" rel="noopener noreferrer">Spellcheck.mn ↗</a>
  </div>
  <p>Click Алдаа шалгах and choose suggestions. In an external browser, paste the text there first and copy your corrections back here.</p>
  <label>Corrected text<textarea id="spellResult" lang="mn" rows="4" placeholder="Зассан бичвэр"></textarea></label>
  <p role="status" id="spellHint"></p>
  <button class="primary" id="spellApply" disabled>Apply to draft</button>`);
 const source=$('#spellOriginal'), result=$('#spellResult'), apply=$('#spellApply'),hint=$('#spellHint');
 source.value=draft;
 $('#spellCopy').onclick=async()=>{
   try{await navigator.clipboard.writeText(draft)}
   catch{source.select();hint.textContent='Press Ctrl+C, then open Spellcheck.mn.';return}
   hint.textContent='Copied. Paste with Ctrl+V on Spellcheck.mn. If blocked, use the website link.';
   window.open(url,'_blank','noopener,noreferrer');
 };
 const validate=()=>{
   const change=result.value, next=original.slice(0,start)+change+original.slice(end);
   const issue=!field.isConnected||field.value!==original?'Draft changed. Reopen spelling review.':
     spellingIssue(draft,change,field.maxLength)|| (next.length>field.maxLength?'Text exceeds the field limit.':'');
   hint.textContent=issue||(draft===change?'No changes.':'Review the correction before applying it.');
   apply.disabled=!!issue||draft===change;
   return next;
 };
 result.oninput=validate;
 const send=$('#spellSend');
 if(send)send.onclick=()=>busy(send,'Checking…',async()=>{
   const response=await pickSource(url,'spell',draft);
   if(response&&result.isConnected){result.value=response.text;validate()}
 });
 apply.onclick=()=>{
   const next=validate();
   if(apply.disabled)return;
   field.value=next;
   field.dispatchEvent(new Event('input',{bubbles:true}));
   modal.close();field.focus();field.setSelectionRange(start,start+result.value.length);
   notice('Spelling applied to the draft. Review before saving.');
 };
}
