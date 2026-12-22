import {spawn} from 'node:child_process';
import {readFileSync,statSync} from 'node:fs';
import {dirname,join} from 'node:path';
import {createInterface} from 'node:readline';
import {portableRoot,portableSize,portableModels,release} from './portable.mjs';

const script=join(import.meta.dirname,'translator.mjs');
function installedSize(root){
  try{
    const marker=join(root,release+'.ready');
    const info=statSync(marker);
    if(info.isFile()&&info.size<=128){
      const hash=readFileSync(marker,'utf8').trim();
      return Object.keys(portableModels).find(k=>portableModels[k].hash===hash);
    }
  }catch{/* First setup has no verified selection. */}
}
function setupEnv(root){
  // Only public, pinned downloads. No API tokens, Node options or model credentials.
  const env=Object.fromEntries(Object.entries(process.env).filter(([k])=>
    /^(SYSTEMROOT|SYSTEMDRIVE|WINDIR|USERPROFILE|LOCALAPPDATA|APPDATA|HOME|TEMP|TMP)$/i.test(k)));
  return {...env,OY_PC_DATA:dirname(dirname(root)),OY_MANAGED_SETUP:'1'};
}

export function createInstaller({root=portableRoot,launch=spawn,pause,resume,
    available=process.platform==='win32'&&process.arch==='x64'&&!process.env.UNSLOTH_BASE_URL}={}){
  let child,closed=false,cancelled=false;
  let job={available,running:false,state:'idle',size:portableSize(root),installed:!!installedSize(root),message:''};
  const status=()=>({...job});
  function cancel(){
    if(job.running&&!cancelled){
      cancelled=true;
      job.message='Таталтыг зогсоож байна…';
      // Closing this pipe aborts both hashing and any active curl/tar process.
      child?.stdin.end();
    }
    return status();
  }
  async function start({size,confirmed}={}){
    if(closed||job.running)throw Error('Суулгалт үргэлжилж байна.');
    if(!available)throw Error('Дотоод орчуулагчийг Windows x64 дээр суулгана.');
    if(confirmed!==true||!['4b','8b'].includes(size))throw Error('Qwen3 4B эсвэл 8B загварыг сонгоод таталтыг баталгаажуулна уу.');
    const label='Qwen3 '+size.toUpperCase();
    job={...job,size,state:'installing',running:true,message:'Дотоод файлуудыг шалгаж байна…'};
    cancelled=false;
    let failure='Таталт амжилтгүй боллоо. Интернэт болон дискний зайг шалгаад дахин оролдоно уу.';
    function finish(code){
      if(!job.running)return;
      child=null;
      const selected=installedSize(root);
      const done=code===0&&selected===size;
      job={...job,running:false,size:selected||size,installed:!!selected,state:done?'completed':cancelled?'cancelled':'failed',
        message:done?label+' суулгалаа. Дотоод орчуулагчийг эхлүүлж байна.':cancelled?'Таталтыг зогсоолоо. Дахин эхлүүлэхэд үргэлжлүүлж татна.':failure};
      if(!closed)resume?.(selected);
    }
    try{
      await pause?.();
      if(closed||cancelled){finish(null);return status()}
      const io=launch(process.execPath,[script,'--install',size],{
        cwd:import.meta.dirname,windowsHide:true,env:setupEnv(root),stdio:['pipe','pipe','pipe']});
      child=io;
      io.stdin.on('error',()=>{});
      io.once('error',()=>finish(null));
      io.once('close',code=>{if(child===io)finish(code)});
      // Interpret known status lines only. Never expose CLI output or paths.
      let phase='Файлуудыг шалгаж байна';
      const progress=line=>{
        if(child!==io||cancelled)return;
        if(/^Downloading llama-/.test(line))phase='Орчуулагчийн програмыг татаж байна';
        else if(line==='Downloading '+portableModels[size].file)phase=label+' татаж байна';
        else if(line.startsWith('Verifying '))phase='Файлын бүрэн бүтэн байдлыг шалгаж байна';
        else if(line.startsWith('Translator: SHA-256 mismatch')){
          failure='Татсан файл баталгаажаагүй тул суулгасангүй. Дахин татна уу.';
          return;
        }else{
          const match=line.match(/\b(100|[0-9]{1,2})(?:\.\d+)?%\s*$/);
          if(match)job.message=phase+' · '+match[1]+'%';
          return;
        }
        job.message=phase+'…';
      };
      for(const input of [io.stdout,io.stderr])createInterface({input}).on('line',progress);
    }catch{
      finish(null);
    }
    return status();
  }
  return {status,start,cancel,dispose(){closed=true;cancel()}};
}
