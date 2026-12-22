import {createHash} from 'node:crypto';
import {closeSync,constants,fstatSync,lstatSync,openSync,readSync} from 'node:fs';
import {join} from 'node:path';
import {crc32,deflateRawSync} from 'node:zlib';
import {extension} from './photos.mjs';
import {photoByteLimit} from './web.mjs';

// Match the Products and Variants sheets in the warehouse catalog importer.
const products=['Code','Name','MnName','Description','CategoryCode','Brand','IsShowLanding','IsPopular','OnSale','MainImage'];
const variants=['ProductCode','Color','Size','Barcode','Images','UnitCode','Weight','FirstBalance'];

// The portable Windows package has no npm dependencies. Write a small classic
// ZIP with known filenames, DEFLATE for XML and STORE for compressed photos.
function zip(entries){
  const body=[],index=[];
  let offset=0;
  for(const [name,content] of entries){
    const path=Buffer.from(name);
    const xml=typeof content==='string',raw=xml?Buffer.from(content):content;
    const bytes=xml?deflateRawSync(raw):raw;
    const header=Buffer.alloc(30);
    header.writeUInt32LE(0x04034b50);
    header.writeUInt16LE(20,4);
    header.writeUInt16LE(0x800,6);
    header.writeUInt16LE(xml?8:0,8);
    header.writeUInt16LE(33,12); // 1980-01-01
    header.writeUInt32LE(crc32(raw),14);
    header.writeUInt32LE(bytes.length,18);
    header.writeUInt32LE(raw.length,22);
    header.writeUInt16LE(path.length,26);
    const record=Buffer.alloc(46);
    record.writeUInt32LE(0x02014b50);
    record.writeUInt16LE(20,4);
    header.copy(record,6,4);
    record.writeUInt32LE(offset,42);
    body.push(header,path,bytes);
    index.push(record,path);
    offset+=header.length+path.length+bytes.length;
  }
  const directory=Buffer.concat(index),end=Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50);
  end.writeUInt16LE(entries.length,8);
  end.writeUInt16LE(entries.length,10);
  end.writeUInt32LE(directory.length,12);
  end.writeUInt32LE(offset,16);
  return Buffer.concat([...body,directory,end]);
}

function text(value){
  if(value==null)return '';
  if(typeof value!=='string'&&!(typeof value==='number'&&Number.isFinite(value)))
    throw Error('Check the warehouse field type.');
  const s=String(value).trim();
  if(s.length>32767||/[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]/u.test(s)||!s.isWellFormed())
    throw Error('A warehouse field cannot be represented in Excel.');
  return s;
}
const xml=s=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
const main='http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const rel='http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const relationships=entries=>'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'+
  entries.map(([type,target],i)=>`<Relationship Id="rId${i+1}" Type="${rel}/${type}" Target="${target}"/>`).join('')+'</Relationships>';

function sheet(headers,rows){
  const widths=headers.map((h,i)=>Math.min(48,Math.max(14,h.length+4,...rows.map(row=>String(row[i]).length+3))));
  const cols=widths.map((w,i)=>`<col min="${i+1}" max="${i+1}" width="${w}" customWidth="1"/>`).join('');
  const data=[headers,...rows].map((row,r)=>{
    const cells=row.map((value,c)=>{
      const ref=String.fromCharCode(65+c)+(r+1);
      if(typeof value==='number')return `<c r="${ref}"><v>${value}</v></c>`;
      if(typeof value==='boolean')return `<c r="${ref}" t="b"><v>${+value}</v></c>`;
      // Literal inline strings retain leading zeros and cannot launch formulas.
      return `<c r="${ref}" t="inlineStr"><is><t xml:space="preserve">${xml(value)}</t></is></c>`;
    }).join('');
    return `<row r="${r+1}">${cells}</row>`;
  }).join('');
  const content=`<worksheet xmlns="${main}"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols>${cols}</cols><sheetData>${data}</sheetData></worksheet>`;
  if(Buffer.byteLength(content)>48*1024*1024)throw Error('The sheet is too large for Warehouse. Export fewer rows.');
  return content;
}

function workbook(sheets){
  const type='application/vnd.openxmlformats-officedocument.spreadsheetml';
  const paths=sheets.map((_,i)=>'worksheets/sheet'+(i+1)+'.xml');
  const types='<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'+
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'+
    '<Default Extension="xml" ContentType="application/xml"/>'+
    `<Override PartName="/xl/workbook.xml" ContentType="${type}.sheet.main+xml"/>`+
    paths.map(path=>`<Override PartName="/xl/${path}" ContentType="${type}.worksheet+xml"/>`).join('')+'</Types>';
  const book=`<workbook xmlns="${main}" xmlns:r="${rel}"><sheets>`+
    sheets.map(([name],i)=>`<sheet name="${name}" sheetId="${i+1}" r:id="rId${i+1}"/>`).join('')+'</sheets></workbook>';
  return zip([
    ['[Content_Types].xml',types],['_rels/.rels',relationships([['officeDocument','xl/workbook.xml']])],
    ['xl/workbook.xml',book],['xl/_rels/workbook.xml.rels',relationships(paths.map(path=>['worksheet',path]))],
    ...sheets.map(([,headers,rows],i)=>['xl/'+paths[i],sheet(headers,rows)])
  ]);
}

export function readPhoto(dir,file){
  if(typeof file!=='string'||!/^[a-f0-9]{64}\.(jpg|png|webp)$/.test(file))throw Error('Invalid photo identifier.');
  const error=Error('A product photo is missing or changed. Check your photos before exporting.');
  try{
    const base=join(dir,'Photos'),path=join(base,file);
    if(!lstatSync(base).isDirectory())throw error;
    const stat=lstatSync(path);
    if(!stat.isFile()||stat.nlink!==1||!stat.size||stat.size>photoByteLimit)throw error;
    const fd=openSync(path,constants.O_RDONLY|(constants.O_NOFOLLOW??0));
    try{
      const actual=fstatSync(fd);
      if(!actual.isFile()||actual.dev!==stat.dev||actual.ino!==stat.ino||actual.size!==stat.size)throw error;
      const bytes=Buffer.alloc(actual.size);
      for(let pos=0;pos<bytes.length;){
        const n=readSync(fd,bytes,pos,bytes.length-pos,pos);
        if(!n)throw error;
        pos+=n;
      }
      const ext=file.split('.')[1],mime=ext==='jpg'?'image/jpeg':'image/'+ext;
      if(createHash('sha256').update(bytes).digest('hex')!==file.slice(0,64)||extension(mime,bytes)!==ext)throw error;
      return bytes;
    }finally{closeSync(fd)}
  }catch{throw error}
}

export function productFiles(record,dir){
  const code=text(record.ref),name=text(record.title),category=text(record.categoryCode)||text(record.category);
  const brand=text(record.brand)||text(record.supplierCode);
  if(!code||!name||!category||!brand)throw Error('Enter a REF, name, category and manufacturer for registration.');
  const rows=record.variants?.length?record.variants:[{barCode:record.barcode}];
  if(!Array.isArray(rows)||rows.length>10000)throw Error('Check the product variants.');
  const known=new Set((record.photos??[]).map(p=>p.file)),needed=new Set(),barcodes=new Set();
  function picture(file){
    if(!file)return '';
    if(typeof file!=='string'||!known.has(file)||!/^([a-f0-9]{64})\.(jpg|png|webp)$/.test(file))
      throw Error('Select a saved photo of this product.');
    needed.add(file);
    if(needed.size>10)throw Error('Choose at most ten photos.');
    return file;
  }
  const base=[code,name,text(record.mnName),text(record.mn)||text(record.en),category,brand,false,false,false,picture(record.photos?.[0]?.file)];
  const details=rows.map((v,i)=>{
    const barcode=text(v?.barCode);
    if(!barcode||barcodes.has(barcode.toLowerCase()))throw Error(`Variant ${i+1} needs a unique barcode.`);
    barcodes.add(barcode.toLowerCase());
    // FirstBalance stays empty so catalog imports never change stock.
    return [code,text(v.colorCode),text(v.sizeCode),barcode,picture(v.photoFile),text(v.unitCode),text(v.weight),''];
  });
  const files=[{name:'oyudent-products.xlsx',bytes:workbook([['Products',products,[base]],['Variants',variants,details]])}];
  if(needed.size)files.push({name:'oyudent-images.zip',bytes:zip([...needed].map(file=>[file,readPhoto(dir,file)]))});
  return files;
}
