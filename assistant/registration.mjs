// Only catalog fields travel with approved AI records. Connections, product links
// and write checkpoints belong to this PC and stay outside learning exports.
import {createHash,randomUUID} from 'node:crypto';
import {database} from './local.mjs';
import {barcodeKeys,codeKey,variantList,generatedCode,validateVariants} from './variants.mjs';
import {createOyudentApi} from './oyudent-api.mjs';
import {productFiles,readPhoto} from './warehouse-files.mjs';

const digest=x=>createHash('sha256').update(JSON.stringify(x)).digest('hex');
const sessionError='Oyudent Warehouse-д дахин нэвтэрнэ үү.';
const checkMessage='Хадгалалт баталгаажаагүй. Давхар бүртгэхээс өмнө Oyudent Warehouse дээр шалгана уу.';
const text=v=>typeof v==='string'?v.trim():'';
const same=(a,b)=>text(a).normalize('NFKC').toLowerCase()===text(b).normalize('NFKC').toLowerCase();
const pack=({name,bytes})=>({name,base64:bytes.toString('base64')});
function ref(options,value,label,required=false){
  const input=text(value);
  if(!input&&!required)return '';
  const exact=options.find(r=>r.code===input);
  const choices=options.filter(r=>same(r.name,input)||same(r.code,input));
  if(exact)return input;
  if(input&&choices.length===1)return choices[0].code;
  throw Error(label+' · Oyudent жагсаалтаас утга сонгоно уу. '+input);
}
function image(dir,record,file){
  if(!/^[0-9a-f]{64}\.(jpg|png|webp)$/.test(file)||!record.photos?.some(p=>p.file===file))throw Error('Зургийн нэр буруу байна.');
  return readPhoto(dir,file);
}
function productCodes(r,refs){
  return {categoryCode:ref(refs.categories,r.categoryCode||r.category,'Ангилал',true),
    supplierCode:ref(refs.suppliers,r.supplierCode||r.brand,'Үйлдвэрлэгч',true)};
}
export function createRegistration({dir,db,client=createOyudentApi(),busy=()=>false,refresh=()=>{}}){
  const ledger=database(dir,'Warehouse-links.json',{links:{}});
  const sessions=new Map();
  let writing=false;
  const sessionTTL=30*60*1000;
  function expire(){
    for(const [key,s] of sessions)if(s.expires<=Date.now())sessions.delete(key);
  }
  const timer=setInterval(expire,60000);timer.unref();
  function summary(){
    const {links}=ledger.get();
    return {links:Object.fromEntries(db.get().records.filter(r=>links[r.id]).map(r=>{
      const l=links[r.id];
      return [r.id,{productId:l.productId,complete:l.complete===true&&l.revision===r.revision,uncertain:!!l.pending}];
    }))};
  }
  function record(x){
    const r=db.get().records.find(v=>v.id===x.id);
    if(!r||r.example||r.revision!==x.revision)throw Error('Бараагаа хадгалаад дахин нээнэ үү.');
    return r;
  }
  async function refs(s){return s.refs??=await client.refs(s.token)}
  async function preview(s,x){
    const r=record(x),options=await refs(s),link=ledger.get().links[r.id];
    if(link?.complete&&link.revision===r.revision)throw Error('Энэ бараа бүртгэлтэй байна.');
    const target=text(x.productId);
    if(link?.productId&&link.productId!==target)throw Error('Өмнө холбосон барааг сонгоно уу.');
    if(link?.pending&&!target)throw Error(checkMessage+' Бүртгэлтэй барааг сонгоно уу.');
    const catalog=await client.products(s.token);
    const existing=target?await client.product(s.token,target):null;
    if(existing&&existing.id!==target)throw Error('Барааны дугаар зөрсөн байна.');
    const codes=productCodes(existing||r,options);
    if(!target&&catalog.some(p=>(!p.supplierCode||p.supplierCode===codes.supplierCode)&&
      (r.ref?codeKey(p.code)===codeKey(r.ref):same(p.name,r.title)))){
      throw Error('Бараа бүртгэлтэй байж магадгүй. “Бүртгэлтэй бараа” хэсгээс хайж сонгоно уу.');
    }
    const product={name:r.title,mnName:r.mnName,code:r.ref,description:r.mn||r.en||r.source,...codes};
    const all=variantList(r),used=all.map(v=>v.barCode).filter(Boolean);
    const local=db.get().records.filter(row=>row.id!==r.id);
    for(const row of local)used.push(...barcodeKeys(row));
    const foreign=new Set(catalog.filter(p=>p.id!==target).flatMap(p=>[p.barCode,...(p.variants||[]).map(v=>v.barCode)]).map(codeKey).filter(Boolean));
    used.push(...foreign,...(existing?.variants||[]).map(v=>v.barCode||''));
    const variants=[];
    for(const [i,v] of all.entries()){
      let barCode=v.barCode;
      if(!barCode&&link?.revision===r.revision&&link?.productId===target)barCode=link.codes?.[i];
      if(!barCode)barCode=generatedCode(await client.barcode(s.token,codes.categoryCode,codes.supplierCode),used);
      used.push(barCode);
      if(variants.some(v=>codeKey(v.barCode)===codeKey(barCode)))throw Error('Баркод давхардаж байна. '+barCode);
      if(foreign.has(codeKey(barCode)))throw Error('Баркод өөр бараанд бүртгэлтэй байна. '+barCode);
      const matches=existing?.variants.filter(a=>codeKey(a.barCode)===codeKey(barCode))||[];
      if(matches.length>1)throw Error('Давхардсан баркод байна. '+barCode);
      const variant={...v,barCode,unitCode:ref(options.units,v.unitCode,'Нэгж'),colorCode:ref(options.colors,v.colorCode,'Өнгө'),
        sizeCode:ref(options.sizes,v.sizeCode,'Барааны хэмжээ')};
      if(matches.length){
        const found=matches[0];
        if(['sizeCode','colorCode','unitCode','weight'].some(k=>variant[k]&&found[k]&&!same(variant[k],found[k])))
          throw Error('Баркод таарсан ч хувилбарын утга зөрсөн байна. '+barCode);
        variant.existingId=found.id;
      }
      variants.push(variant);
    }
    validateVariants({...r,variants},local);
    const mainPhoto=!target?r.photos?.[0]?.file||'':'';
    for(const file of new Set([mainPhoto,...variants.filter(v=>!v.existingId).map(v=>v.photoFile)].filter(Boolean)))image(dir,r,file);
    const plan={id:r.id,revision:r.revision,productId:target,existingName:existing?.name||'',product,mainPhoto,variants,
      key:randomUUID(),recovering:!!link?.pending};
    s.plan={...plan,fingerprint:digest(r),previous:digest(link||{}),expires:Date.now()+300000};
    return plan;
  }
  async function register(s,x){
    const p=s.plan;
    if(!p||p.key!==x.key||x.confirmed!==true||p.expires<Date.now())throw Error('Бүртгэх мэдээллээ дахин шалгаж баталгаажуулна уу.');
    s.plan=null;
    const r=record(p),prev=ledger.get().links[r.id];
    if(digest(r)!==p.fingerprint||digest(prev||{})!==p.previous)throw Error('Барааны мэдээлэл өөрчлөгдсөн. Дахин шалгана уу.');
    if(p.recovering&&x.checked!==true)throw Error(checkMessage);
    const l={productId:p.productId,revision:r.revision,codes:p.variants.map(v=>v.barCode),complete:false,pending:''};
    const save=()=>ledger.update(d=>{d.links[r.id]=structuredClone(l)});
    async function step(description,fn,commit){
      l.pending=description;save();
      let result;
      try{result=await fn()}catch(e){
        if(!e.uncertain){l.pending='';save()}
        throw e;
      }
      commit(result);l.pending='';save();
    }
    if(!l.productId)await step('Бараа',()=>client.createProduct(s.token,p.product),id=>{l.productId=id});
    const warnings=[];
    async function photo(file,variantId){
      if(!file)return;
      try{await client.upload(s.token,l.productId,variantId,file,image(dir,r,file))}
      catch{warnings.push(variantId?'Хувилбарын зураг хадгалагдсангүй · '+variantId:'Барааны зураг хадгалагдсангүй.')}
    }
    await photo(p.mainPhoto,null);
    for(const v of p.variants){
      if(v.existingId)continue;
      const {barCode,weight,unitCode,sizeCode,colorCode}=v;
      await step(barCode,()=>client.createVariant(s.token,{productId:l.productId,barCode,weight,unitCode,sizeCode,colorCode}),id=>{v.existingId=id});
      await photo(v.photoFile,v.existingId);
    }
    // Store the reviewed generated barcodes, never the authentication data.
    const variants=p.variants.map(({existingId,...v})=>v);
    const next={...r,variants,barcode:variants[0].barCode,categoryCode:p.product.categoryCode,supplierCode:p.product.supplierCode};
    validateVariants(next,db.get().records);
    next.revision++;next.updated=new Date().toISOString();
    db.update(d=>{d.records[d.records.findIndex(row=>row.id===r.id)]=next});
    l.complete=true;l.revision=next.revision;save();refresh();
    return {id:l.productId,warnings};
  }
  async function handle(action,x={}){
    expire();
    if(action==='productsFile')return {files:productFiles(record(x),dir).map(pack)};
    if(action==='login'){
      const token=await client.login(x.username,x.password);
      const session=randomUUID();
      sessions.set(session,{token,expires:Date.now()+sessionTTL});
      return {session};
    }
    const s=sessions.get(x.session);
    if(action==='logout'){sessions.delete(x.session);return {ok:true}}
    if(!s)throw Error(sessionError);
    s.expires=Date.now()+sessionTTL;
    try{
      if(action==='refs')return await refs(s);
      if(action==='catalog')return await client.products(s.token);
      if(action==='barcode'){
        const {categoryCode,supplierCode}=productCodes(x,await refs(s));
        const used=Array.isArray(x.taken)?x.taken.map(text):[];
        for(const row of db.get().records)used.push(...barcodeKeys(row));
        return {barCode:generatedCode(await client.barcode(s.token,categoryCode,supplierCode),used)};
      }
      if(action==='preview')return await preview(s,x);
      if(action==='register'){
        if(writing||busy())throw Error('Өөр үйлдэл хийгдэж байна. Түр хүлээнэ үү.');
        writing=true;
        try{return await register(s,x)}
        finally{writing=false}
      }
      throw Error('Unknown warehouse action.');
    }catch(e){
      if(e.status===401)sessions.delete(x.session);
      throw e;
    }
  }
  return {handle,summary,writing:()=>writing,dispose(){clearInterval(timer);sessions.clear()}};
}
