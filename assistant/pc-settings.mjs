import {database} from './local.mjs';
import {detectGPU,eligibleGPU} from './gpu.mjs';

// These preferences belong to one PC. They never enter product exports or sync.
export function createPCSettings(dir,{probe=detectGPU,defaults={}}={}){
  const info=probe();
  const gpu=info.gpu?.name||'';
  const eligible=eligibleGPU(gpu);
  const reason=eligible?'':gpu?
    'NVIDIA GeForce RTX 3060 буюу түүнээс дээш ангиллын карт шаардлагатай.':
    'NVIDIA GeForce RTX 3060 буюу түүнээс дээш ангиллын карт илэрсэнгүй. NVIDIA драйвераа шалгана уу.';
  const db=database(dir,'PC-settings.json',{ai:defaults.ai===true,internet:defaults.internet===true});
  // Do not automatically restart inference after a GPU or driver change.
  if(!eligible&&db.get().ai)db.update(d=>{d.ai=false});
  const settings=db.get();
  let ai=eligible&&settings.ai===true,internet=settings.internet===true;
  const state=()=>({ai,internet,eligible,gpu,reason});
  function validate(x){
    if(typeof x?.ai!=='boolean'||typeof x.internet!=='boolean')throw Error('AI болон интернэтийн тохиргоог шалгана уу.');
    if(x.ai&&!eligible)throw Error(reason);
  }
  function save(x){
    validate(x);
    db.update(d=>{d.ai=x.ai;d.internet=x.internet});
    ai=x.ai;internet=x.internet;
    return state();
  }
  function requireAI(){
    if(!ai)throw Error(reason||'Энэ компьютер дээр AI унтраалттай байна.');
  }
  function authorize(action,input){
    const remote=network.has(action)||(action==='setSync'&&input.enabled!==false)||
        (action.startsWith('wh.')&&!['wh.logout','wh.productsFile'].includes(action));
    if(remote&&!internet)throw Error('Интернэт унтраалттай байна. Энэ үйлдэлд интернэт шаардлагатай.');
    if(inference.has(action))requireAI();
    // Exact matches from the approved library are available even with AI off.
    return remote||inference.has(action)||action==='translate'||(action==='model'&&ai);
  }
  return {info,state,validate,save,authorize,requireAI,get ai(){return ai},get internet(){return internet}};
}
const inference=new Set(['installTranslator','train','evaluate','prepareBase','connectStudio','disconnectStudio','modelRollback','useAdapter']);
const network=new Set([
  'installTranslator',
  'search','inspect','configureSearch','productSearch','readProduct','runAgent','onlineDetails','readCatalogue',
  'discover','beginImport','getPhotos','prepareBase','githubOut','githubPreview','syncNow'
]);
