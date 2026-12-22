const columns=['barCode','weight','unitCode','colorCode','sizeCode','photoFile'];
export const codeKey=value=>String(value||'').trim().normalize('NFKC').toLowerCase().replace(/\s+/gu,'');
export function barcodeKeys(r) {
  return new Set([r.barcode,...(r.variants||[]).map(v=>v.barCode)].map(codeKey).filter(Boolean));
}
const value=x=>{
  if(x==null)return '';
  if(typeof x!=='string'||x.trim().length>160||/[\u0000-\u001f\u007f]/u.test(x))throw Error('Check the variant fields. Use text up to 160 characters.');
  return x.trim();
};
export function addVariantFields(item,input){
  for(const k of ['categoryCode','supplierCode'])if(input[k])item[k]=value(input[k]);
  if(input.variants===undefined)return item;
  const rows=input.variants;
  if(!Array.isArray(rows)||!rows.length||rows.length>100)throw Error('Choose between one and 100 variants.');
  const seen=new Set();
  item.variants=rows.map((row,i)=>{
    if(!row||typeof row!=='object'||Array.isArray(row))throw Error('Invalid variant.');
    const v=Object.fromEntries(columns.map(k=>[k,value(row[k])]));
    if(v.photoFile&&!/^[0-9a-f]{64}\.(jpg|png|webp)$/.test(v.photoFile))throw Error('Invalid variant photo.');
    const key=codeKey(v.barCode);
    if(key&&seen.has(key))throw Error('Хувилбар '+(i+1)+' · Давхардсан баркод: '+v.barCode);
    if(key)seen.add(key);
    return v;
  });
  item.barcode=item.variants[0].barCode;
  return item;
}
export function validateVariants(r,records){
  if(!r.variants?.length)return;
  const own=barcodeKeys(r);
  for(const v of r.variants){
    if(v.photoFile&&!r.photos?.some(p=>p.file===v.photoFile))throw Error('Select a saved product photo for each variant, or leave the photo empty.');
  }
  for(const other of records)if(other.id!==r.id&&[...barcodeKeys(other)].some(b=>own.has(b)))
    throw Error('Barcode already saved on '+other.title+'. Open that product to edit its variants.');
}
export function variantList(r){
  return r.variants?.length?r.variants:[{barCode:r.barcode||'',weight:'',unitCode:'',colorCode:'',sizeCode:'',photoFile:''}];
}
export function generatedCode(base,taken){
  const seed=value(base);
  if(!seed)throw Error('Oyudent did not return a barcode.');
  const m=/^([^-]+-[^-]+-[^-]+-)(\d+)$/.exec(seed);
  const used=new Set(taken.map(codeKey));
  if(!m){
    if(used.has(codeKey(seed)))throw Error('The generated barcode is already used. Enter a unique barcode.');
    return seed;
  }
  let sequence=BigInt(m[2]);
  for(const code of taken){
    const suffix=code.slice(m[1].length);
    if(code.startsWith(m[1])&&/^\d+$/.test(suffix)&&BigInt(suffix)>sequence)sequence=BigInt(suffix);
  }
  return value(m[1]+String(sequence+1n).padStart(5,'0'));
}
