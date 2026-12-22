// Treat a missing hardware report as an offline PC. Only the server can approve a GPU.
export function pcMode(value){
 const eligible=value?.eligible===true;
 return {
   ai:eligible&&value.ai===true,
   internet:value?.internet===true,
   eligible,
   gpu:value?.gpu||'NVIDIA GPU илэрсэнгүй',
   reason:value?.reason||(!eligible?'NVIDIA GeForce RTX 3060 буюу түүнээс дээш карт шаардлагатай.':'')
 };
}

export function mountPC({host,initial,save,changed,notice}){
 const body=host.ownerDocument.body;
 host.innerHTML=`
   <div class="pc-switches">
     <button type="button" role="switch" id="pcAI" aria-describedby="pcHardware" aria-label="Local AI" disabled>PC AI</button>
     <button type="button" role="switch" id="pcInternet" aria-describedby="pcNetwork" aria-label="Internet" disabled>Интернэт</button>
   </div>
   <div class="pc-status" aria-live="polite">
     <strong id="pcGPU"></strong>
     <span id="pcNetwork"></span>
     <span id="pcHardware"></span>
   </div>`;
 const find=id=>host.querySelector('#'+id);
 const controls={ai:find('pcAI'),internet:find('pcInternet')};
 let mode=pcMode(initial),pending=false;
 function paint(){
   for(const [key,button] of Object.entries(controls)){
     body.dataset[key]=mode[key]?'on':'off';
     button.setAttribute('aria-checked',String(mode[key]));
     button.disabled=pending||(key==='ai'&&!mode.eligible);
   }
   host.setAttribute('aria-busy',String(pending));
   find('pcGPU').textContent=mode.gpu;
   find('pcHardware').textContent=mode.reason||(mode.ai?'AI энэ компьютер дээр ажиллана.':'AI унтраалттай.');
   find('pcNetwork').textContent=mode.internet?'Вэб хайлт зөвшөөрсөн':'Зөвхөн энэ компьютер';
 }
 for(const [key,button] of Object.entries(controls)){
   button.onclick=async()=>{
     if(button.disabled||pending)return;
     pending=true;
     paint();
     try{
       const updated=await save({ai:mode.ai,internet:mode.internet,[key]:!mode[key]});
       if(!host.isConnected)return;
       mode=pcMode(updated);
       changed(updated);
     }catch(error){
       notice(error.message);
     }finally{
       pending=false;
       if(host.isConnected)paint();
     }
   };
 }
 paint();
}

// Only a loopback Warehouse parent should receive a saved record reference.
export function warehouseOrigin(referrer){
 try{
   const url=new URL(referrer);
   if(['http:','https:'].includes(url.protocol)&&['localhost','127.0.0.1','[::1]'].includes(url.hostname)&&!url.username&&!url.password)return url.origin;
 }catch{}
 return '';
}

export function useInWarehouse({record,dirty,referrer=document.referrer,frame=window}){
 if(!record?.id||dirty||frame.parent===frame)return false;
 const origin=warehouseOrigin(referrer);
 if(!origin)return false;
 frame.parent.postMessage({type:'oyudent-product-draft',id:record.id},origin);
 return true;
}

// Installation is an explicit action. Enabling either switch never downloads files.
const sizes={'4b':'Qwen3 4B · 2.5 GB','8b':'Qwen3 8B · 5.03 GB'};
export function installationRequest(mode,installer,size,confirmed){
 if(!mode.ai||!mode.eligible||!mode.internet||!installer?.available||installer.running||
   !Object.hasOwn(sizes,size)||confirmed!==true)return null;
 return {size,confirmed:true};
}

export function mountInstaller({host,mode,installer,start,cancel,notice}){
 const visible=mode.ai&&mode.eligible&&installer?.available;
 host.hidden=!visible;
 if(!visible)return;
 const size=installer.size==='8b'?'8b':'4b';
 const active=installer.running===true;
 host.innerHTML=`<div class="row between"><h3>Qwen3 · Local translator</h3>
    <span class="badge">${active?'Installing':installer.installed?'Installed':'Setup'}</span></div>
   <p role="status" id="installStatus"></p>
   ${active?'<p>Keep Warehouse open until setup finishes. You can close this dialog and continue editing products.</p><button type="button" id="cancelInstall">Cancel setup</button>':
     mode.internet?`<label>Model<select id="installSize">
       ${Object.entries(sizes).map(([key,label])=>'<option value="'+key+'" '+(size===key?'selected':'')+'>'+label+'</option>').join('')}
     </select></label>
     <small>Choose 4B below 11 GiB of VRAM. Allow extra disk space for the runtime. Once installed, translation works offline.</small>
     <label class="check"><input type="checkbox" id="installConfirm">
       <span>Download the selected model from Hugging Face and runtime files from GitHub if missing, then restart the local translator.</span>
     </label>
     <button class="primary" id="installTranslator" type="button" disabled></button>`:
     '<p>Turn on Интернэт to install or switch models. You can turn it off again after setup.</p>'}`;
 const find=id=>host.querySelector('#'+id);
 const status=find('installStatus');
 status.textContent=installer.message||(active?'Installing '+sizes[size]+'…':installer.installed?sizes[size]+' on this PC.':'');
 status.hidden=!status.textContent;
 if(active){
   const stop=find('cancelInstall');
   stop.onclick=async()=>{
     if(stop.disabled)return;
     stop.disabled=true;
     try{await cancel()}
     catch(error){stop.disabled=false;notice(error.message)}
   };
   return;
 }
 if(!mode.internet)return;
 const select=find('installSize'),confirm=find('installConfirm'),button=find('installTranslator');
 const update=()=>{
   button.disabled=!confirm.checked;
   button.textContent='Set up '+sizes[select.value];
 };
 select.onchange=()=>{confirm.checked=false;update()};
 confirm.onchange=update;
 update();
 button.onclick=async()=>{
   const request=installationRequest(mode,installer,select.value,confirm.checked);
   if(!request||button.disabled)return;
   button.disabled=confirm.disabled=select.disabled=true;
   try{await start(request)}
   catch(error){
     if(host.isConnected){confirm.disabled=select.disabled=false;confirm.checked=false;update()}
     notice(error.message);
   }
 };
}
