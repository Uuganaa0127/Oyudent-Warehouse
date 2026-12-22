import {$,api,ask,esc,modal,notice,popup} from './common.js';
let session='',references=null;
const post=async(action,params={})=>{
  try{return await api('wh.'+action,{...params,session})}
  catch(err){
    if(/дахин нэвтэрнэ/.test(err.message)){session='';references=null;updateConnection()}
    throw err;
  }
};
const q=selector=>modal.querySelector(selector);
const refLabel=(value,items=[])=>items.find(i=>i.code===value)?.name||value;
const opts=items=>items?.map(r=>`<option value="${esc(r.code)}">${esc(r.name)}</option>`).join('')||'';
const labels=v=>[v.weight,refLabel(v.unitCode,references?.units),refLabel(v.colorCode,references?.colors),refLabel(v.sizeCode,references?.sizes),v.barCode].filter(Boolean).join(' · ');
const refKey=r=>({id:r.id,revision:r.revision});
function show(title,body){
  popup(title,'<div class="wh-modal">'+body+'</div>');modal.scrollTop=0;
}
function run(button,task){
  if(!button||button.disabled)return;
  button.disabled=true;
  button.setAttribute('aria-busy','true');
  const error=modal.open?q('#modalError'):$('#whError')||$('#errorHome');
  if(error)error.textContent='';
  Promise.resolve().then(task).catch(e=>{
    const field=modal.open?q('#modalError'):$('#whError')||$('#errorHome');
    if(field){field.textContent=e.message;field.scrollIntoView({block:'nearest'})}
    else notice(e.message);
  }).finally(()=>{button.disabled=false;button.removeAttribute('aria-busy')});
}
function updateConnection(){
  const b=$('#whConnect');
  if(b){
    b.textContent=session?'Oyudent · Гарах':'Oyudent-д нэвтрэх';
    b.classList.toggle('tint',!!session);
  }
  for(const list of document.querySelectorAll('[data-wh-list]'))list.innerHTML=opts(references?.[list.dataset.whList]);
}
function login(next){
  show('Oyudent Warehouse',`<form id="whLogin" data-online class="stack" autocomplete="off">
    <p>Нэвтрэх мэдээллийг api.oyudent.com руу илгээнэ. Нууц үгийг файлд хадгалахгүй. 30 минут ашиглаагүй үед холболт хаагдана.</p>
    <label>Нэвтрэх нэр<input required name="username" autocomplete="username" maxlength="200"></label>
    <label>Нууц үг<input type="password" required name="password" autocomplete="current-password" maxlength="500"></label>
    <button class="primary">Нэвтрэх</button></form>`);
  const form=q('#whLogin');
  form.onsubmit=e=>{
    e.preventDefault();
    run(form.querySelector('button'),async()=>{
      const password=form.elements.password.value;
      form.elements.password.value='';
      const result=await post('login',{username:form.elements.username.value,password});
      if(!form.isConnected||!modal.open){await api('wh.logout',{session:result.session});return}
      session=result.session;updateConnection();
      modal.close();
      await next();
    });
  };
}
async function loadReferences(){
  if(!references)references=await post('refs');
  updateConnection();
  return references;
}
function connect(next){return session?next():login(next)}
function download({name,base64}){
  const raw=atob(base64),bytes=new Uint8Array(raw.length);
  for(let i=0;i<raw.length;i++)bytes[i]=raw.charCodeAt(i);
  const type=name.endsWith('.zip')?'application/zip':'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  const url=URL.createObjectURL(new Blob([bytes],{type}));
  const a=document.createElement('a');a.href=url;a.download=name;document.body.append(a);a.click();a.remove();
  setTimeout(()=>URL.revokeObjectURL(url),60000);
}
async function offlineProduct(r){
  const {files}=await post('productsFile',refKey(r));
  show('Бараа импортлох',`<p><strong>${esc(r.title)}</strong> · ${r.variants?.length||1} хувилбар</p>
    <p>Oyudent Warehouse → Бараа → Бараа импортлох хэсэгт доорх файлыг оруулна уу. Зургийн ZIP байвал хамт сонгоорой.</p>
    <div class="row">${files.map((f,i)=>`<button data-file="${i}" class="${i?'':'primary'}">↓ ${esc(f.name)}</button>`).join('')}</div>
    <p>Ангилал, үйлдвэрлэгч, нэгж, өнгө, хэмжээний кодыг “Урьдчилан шалгах” үйлдлээр шалгана уу. Эхний үлдэгдэл орохгүй.</p>`);
  for(const btn of modal.querySelectorAll('[data-file]'))btn.onclick=()=>download(files[+btn.dataset.file]);
}
export function searchCatalog(list,input){
  const keys=input.trim().toLowerCase().split(/\s+/);
  return list.filter(r=>{
    const all=[r.name,r.mnName,r.code,r.barCode,r.supplier,...(r.variants||[]).flatMap(v=>[v.barCode,v.label])].join(' ').toLowerCase();
    return keys.every(k=>all.includes(k));
  });
}
function picker(products,{title,submit,action}){
  let checked='';
  show(title,`<input id="whFind" aria-label="Бүртгэлтэй бараа хайх" placeholder="Нэр, лавлах дугаар эсвэл баркод">
    <div class="wh-results"></div><div class="row between"><span id="whPicked"></span>
    <button class="primary" id="whContinue">${esc(action)}</button></div>`);
  const field=q('#whFind'),results=q('.wh-results'),proceed=q('#whContinue');
  function count(){
    q('#whPicked').textContent=checked?'1 бараа сонгосон':'Бараа сонгоно уу';
    proceed.disabled=!checked;
  }
  function draw(){
    const visible=searchCatalog(products,field.value);
    results.innerHTML=visible.slice(0,100).map((r,i)=>`<label class="wh-choice"><input type="radio" name="picked" value="${i}" ${checked===r.id?'checked':''}>
      <span><b>${esc(r.name)}</b><small>${esc([r.mnName,r.code,r.supplier,r.id].filter(Boolean).join(' · '))}</small></span></label>`).join('')||
      '<p>Тохирох бараа олдсонгүй.</p>';
    if(visible.length>100)results.insertAdjacentHTML('beforeend','<p>Эхний 100 үр дүн. Хайлтаа нарийвчилна уу.</p>');
    results.onchange=e=>{
      const row=visible[+e.target.value];
      checked=e.target.checked?row.id:'';
      count();
    };
    count();
  }
  field.oninput=draw;draw();
  proceed.onclick=()=>run(proceed,()=>submit(checked));
}
async function reviewRegistration(r,productId,reload){
  const p=await post('preview',{...refKey(r),productId});
  const a=p.product;
  const mode=p.productId?'Бүртгэлтэй бараанд хувилбар нэмэх':'Шинэ бараа бүртгэх';
  show(mode,`<div class="wh-summary">${p.mainPhoto?`<img alt="" src="/photos/${esc(p.mainPhoto)}">`:''}
    <div><h3>${esc(p.existingName||a.name)}</h3><p>${p.productId?'ID '+esc(p.productId):esc([a.mnName,a.code].filter(Boolean).join(' · '))}</p>
    <small>${esc(refLabel(a.supplierCode,references?.suppliers))} · ${esc(refLabel(a.categoryCode,references?.categories))}</small></div></div>
    ${p.productId?'<p>Үндсэн барааны мэдээлэл хэвээр үлдэнэ. Зөвхөн шинэ баркодтой хувилбарыг нэмнэ.</p>':`<p class="wh-desc">${esc(a.description)}</p>`}
    <div class="wh-results">${p.variants.map((v,i)=>`<div class="wh-summary">${v.photoFile?`<img alt="" src="/photos/${esc(v.photoFile)}">`:''}
    <div><b>${i+1}. ${esc(labels(v))}</b><small>${v.existingId?'Бүртгэлтэй · холбох':'Шинэ хувилбар'}</small></div></div>`).join('')}</div>
    <p>Энэ үйлдэл Oyudent системд бүртгэл үүсгэнэ. Үлдэгдэл өөрчлөгдөхгүй.</p>
    ${p.recovering?'<label class="check"><input type="checkbox" id="whRecovery"> Өмнөх оролдлогыг Oyudent дээр шалгасан.</label>':''}
    <label class="check"><input type="checkbox" id="whAgree"> Бараа, зураг, баркод, хувилбаруудыг шалгасан.</label>
    <div class="row end"><button id="whCommit" data-online class="primary" disabled>Баталгаажуулж бүртгэх</button></div>`);
  const commit=q('#whCommit'),agree=q('#whAgree'),recovery=q('#whRecovery');
  const update=()=>{commit.disabled=!agree.checked||!!(recovery&&!recovery.checked)};
  agree.onchange=update;if(recovery)recovery.onchange=update;
  commit.onclick=()=>run(commit,async()=>{
    const cancel=e=>e.preventDefault();modal.addEventListener('cancel',cancel);
    const close=q('.close');close.disabled=true;agree.disabled=true;if(recovery)recovery.disabled=true;
    let result;
    try{
      result=await post('register',{key:p.key,confirmed:true,checked:!!recovery?.checked});
    }catch(err){
      commit.hidden=true;agree.checked=false;
      try{await reload(r.id)}catch{}
      throw err;
    }finally{close.disabled=false;modal.removeEventListener('cancel',cancel)}
    show('Бараа бүртгэгдлээ',`<p>${esc(p.existingName||a.name)} · ID ${esc(result.id)}</p>
      ${result.warnings.map(w=>`<p class="danger">${esc(w)}</p>`).join('')}
      <p>Үлдэгдэл өөрчлөгдөөгүй.</p>`);
    await reload(r.id);
  });
}
function registrationMenu(r,link,reload){
  show('Бараа бүртгэх',`<p><strong>${esc(r.title)}</strong> · ${r.variants?.length||1} хувилбар</p>
    ${link?.uncertain?'<p class="danger">Өмнөх хадгалалтыг Oyudent дээр шалгана уу. Давхар бүртгэхээс сэргийлж байгаа бараагаа сонгоно уу.</p>':''}
    <div class="wh-menu">
    ${link?.complete?'<p>Бүртгэлтэй · ID '+esc(link.productId)+'</p>':
      (link?.productId||link?.uncertain?'':'<button class="primary" id="whRegisterNew" data-online>Шинэ бараа бүртгэх</button>')+
      '<button id="whRegisterExisting" data-online>Бүртгэлтэй бараанд хувилбар нэмэх</button>'}
    <button id="whProductFile">Бараа, хувилбар · Excel татах</button></div>
    <p data-online>Шууд бүртгэхэд Oyudent нэвтрэлт шаардлагатай. Баркод хоосон бол урьдчилан харах үед үүсгэнэ.</p>`);
  if(q('#whRegisterNew'))q('#whRegisterNew').onclick=e=>run(e.currentTarget,()=>connect(async()=>{
    await loadReferences();await reviewRegistration(r,'',reload);
  }));
  if(q('#whRegisterExisting'))q('#whRegisterExisting').onclick=e=>run(e.currentTarget,()=>connect(async()=>{
    await loadReferences();
    if(link?.productId)return reviewRegistration(r,link.productId,reload);
    picker(await post('catalog'),{title:'Бүртгэлтэй бараа хайх',action:'Хувилбар шалгах',submit:id=>reviewRegistration(r,id,reload)});
  }));
  q('#whProductFile').onclick=e=>run(e.currentTarget,()=>offlineProduct(r));
}
export function mountInventoryHeader(){
  const connectButton=$('#whConnect');
  connectButton.onclick=e=>run(e.currentTarget,async()=>{
    if(session){
      try{await post('logout')}finally{session='';references=null;updateConnection()}
      notice('Oyudent холболт хаагдлаа.');
    }else login(async()=>{await loadReferences();notice('Oyudent · Лавлах мэдээлэл бэлэн.')});
  });
  updateConnection();
}

const fields=['barCode','weight','unitCode','colorCode','sizeCode','photoFile'];
const textInput=(label,key,code,value,placeholder,first=false)=>`<label>${esc(label)}
  <input data-variant="${key}" ${first?'name="barcode"':''} maxlength="160" value="${esc(value)}"
  ${code?`list="wh-${code}"`:''} placeholder="${esc(placeholder)}"></label>`;
export function variantMarkup(row,i,n){
  return `<div class="wh-variant">
    <div class="row between"><b>Хувилбар ${i+1}</b>
      <div class="row"><button type="button" data-wh-action="copy">Хувилах</button>
      <button type="button" data-wh-action="remove" class="ghost danger" ${n<2?'disabled':''}>Хасах</button></div></div>
    <div class="wh-bar">
      ${textInput('Хувилбарын баркод','barCode','',row.barCode,'Уншуулах эсвэл үүсгэх',i===0)}
      <button type="button" data-wh-action="generate" data-online>Баркод үүсгэх</button>
    </div>
    <div class="wh-four">
      ${textInput('Хэмжээ / жин','weight','',row.weight,'0.5 мл')}
      ${textInput('Нэгж','unitCode','units',row.unitCode,'ш')}
      ${textInput('Өнгө','colorCode','colors',row.colorCode,'A1')}
      ${textInput('Барааны хэмжээ','sizeCode','sizes',row.sizeCode,'M')}
    </div>
    <div class="wh-picture"><img alt="Хувилбарын зураг" hidden>
      <select data-variant="photoFile" aria-label="Хувилбар ${i+1} · зураг сонгох"></select>
      <input type="file" accept="image/png,image/jpeg,image/webp" hidden>
      <button type="button" data-wh-action="photo">Зураг нэмэх</button>
    </div>
  </div>`;
}
export function mountVariants({record:r,link,getPhotos,addFile,edit,save,reload,example}){
  const host=$('#whVariants'),form=$('#editor');
  const listNames=['suppliers','categories','colors','units','sizes'];
  host.innerHTML=`<div class="row between"><h3>Хувилбарууд <span class="badge" id="whCount"></span></h3>
    <button type="button" id="whRefs" data-online>Лавлах утга татах</button></div>
    <div class="grid"><label>Үйлдвэрлэгчийн код<input name="supplierCode" maxlength="160" list="wh-suppliers" placeholder="Үйлдвэрлэгчээр хайх" value="${esc(r.supplierCode)}"></label>
    <label>Ангиллын код<input name="categoryCode" list="wh-categories" maxlength="160" placeholder="Ангиллаар хайх" value="${esc(r.categoryCode)}"></label></div>
    ${listNames.map(name=>`<datalist id="wh-${name}" data-wh-list="${name}"></datalist>`).join('')}
    <p>Лавлах утгыг Oyudent-ээс татах эсвэл кодоо оруулна уу. Барааны эхний зургийг үндсэн зураг болгоно.</p>
    <div id="whRows"></div>
    <button type="button" class="tint" id="whAdd">＋ Хувилбар нэмэх</button>
    <div id="whError" role="alert"></div>`;
  const rows=$('#whRows');
  const get=(el,k)=>el.querySelector('[data-variant="'+k+'"]');
  const nodes=()=>[...rows.children];
  function read(){
    return nodes().map(el=>Object.fromEntries(fields.map(key=>[key,get(el,key).value])));
  }
  function pictures(selected){
    const photos=getPhotos();
    nodes().forEach((el,i)=>{
      const field=get(el,'photoFile'),img=el.querySelector('img'),current=selected?.[i]?.photoFile??field.value;
      field.innerHTML='<option value="">Зураггүй</option>'+photos.map((p,j)=>`<option value="${esc(p.file)}">Барааны зураг ${j+1}</option>`).join('');
      field.value=photos.some(p=>p.file===current)?current:'';
      img.hidden=!field.value;
      if(field.value)img.src='/photos/'+field.value;else img.removeAttribute('src');
    });
  }
  function draw(values,focus){
    rows.innerHTML=values.map((v,i)=>variantMarkup(v,i,values.length)).join('');
    pictures(values);
    $('#whCount').textContent=String(values.length);
    $('#whAdd').disabled=values.length>=100;
    for(const button of rows.querySelectorAll('[data-wh-action="copy"]'))button.disabled=values.length>=100;
    if(focus!=null)get(nodes()[focus],'barCode').focus();
  }
  draw(r.variants?.length?r.variants:[{barCode:r.barcode}]);
  updateConnection();
  function changed(){edit();$('#whError').textContent=''}
  rows.oninput=e=>{
    if(e.target.dataset.variant){changed();if(e.target.dataset.variant==='photoFile')pictures()}
  };
  rows.onchange=e=>{
    const input=e.target,el=input.closest('.wh-variant');
    if(!el||input.type!=='file'||!input.files.length)return;
    const file=input.files[0];input.value='';
    run(el.querySelector('[data-wh-action="photo"]'),async()=>{
      const p=await addFile(file);
      if(!p||!el.isConnected)return;
      get(el,'photoFile').value=p.file;pictures();changed();
    });
  };
  rows.onclick=async e=>{
    const button=e.target.closest('button[data-wh-action]');
    if(!button)return;
    const el=button.closest('.wh-variant'),index=nodes().indexOf(el);
    const values=read();
    switch(button.dataset.whAction){
      case 'photo':el.querySelector('input[type="file"]').click();break;
      case 'remove':
        if(values.length<=1)return;
        if(Object.values(values[index]).some(Boolean)&&!await ask('Энэ хувилбарыг хасах уу?'))return;
        values.splice(index,1);draw(values);changed();break;
      case 'copy':
        if(values.length>=100)return;
        values.splice(index+1,0,{...values[index],barCode:''});draw(values,index+1);changed();break;
      case 'generate':
        run(button,()=>connect(async()=>{
          const field=get(el,'barCode'),before=field.value;
          if(before&&!await ask('Оруулсан баркодыг шинээр үүсгэх үү?'))return;
          const info=Object.fromEntries(new FormData(form));
          const {barCode}=await post('barcode',{category:info.category,brand:info.brand,categoryCode:info.categoryCode,supplierCode:info.supplierCode,taken:read().map(v=>v.barCode)});
          if(!field.isConnected||field.value!==before||read().some(v=>v.barCode===barCode))throw Error('Хувилбар өөрчлөгдлөө. Дахин оролдоно уу.');
          field.value=barCode;changed();
        }));break;
    }
  };
  $('#whAdd').onclick=()=>{
    const values=read();if(values.length>=100)return;
    values.push({});draw(values,values.length-1);changed();
  };
  $('#whRefs').onclick=e=>run(e.currentTarget,()=>connect(async()=>{
    references=null;
    const options=await loadReferences();
    if(!form.isConnected)return;
    for(const [name,from,items] of [['supplierCode','brand',options.suppliers],['categoryCode','category',options.categories]]){
      const target=form.elements[name],needle=form.elements[from].value.trim().toLowerCase();
      const matches=items.filter(o=>o.name.toLowerCase()===needle||o.code.toLowerCase()===needle);
      if(!target.value&&needle&&matches.length===1){target.value=matches[0].code;changed()}
    }
    notice('Лавлах утгуудыг татлаа.');
  }));
  if(r.variantRequests?.length){
    const label=document.createElement('label');
    label.textContent='Хуулах хувилбар';
    const choice=document.createElement('select');
    choice.id='whCopyVariant';
    r.variants.forEach((v,i)=>choice.add(new Option((i+1)+'. '+labels(v),String(i))));
    label.append(choice);$('#whRequestChoice').append(label);
  }
  if(!example){
    const register=$('#whRegister');
    register.onclick=e=>run(e.currentTarget,async()=>{
      const saved=await save();
      if(saved)registrationMenu(saved,link?.complete&&r.revision!==saved.revision?{...link,complete:false}:link,reload);
    });
  }else host.querySelectorAll('button').forEach(b=>b.disabled=true);
  return {read,pictures};
}
