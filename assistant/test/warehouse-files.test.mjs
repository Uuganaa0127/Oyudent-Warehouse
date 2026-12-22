import {test} from 'node:test';
import assert from 'node:assert/strict';
import {crc32,inflateRawSync} from 'node:zlib';
import {mkdtempSync,rmSync,symlinkSync,renameSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {storeBytes} from '../photos.mjs';
import {productFiles} from '../warehouse-files.mjs';

// Follow the central directory as a normal ZIP reader would, independently of
// the archive writer. Verify all offsets, checksums and original file sizes.
function unpack(bytes){
  assert.ok(Buffer.isBuffer(bytes));
  const end=bytes.length-22,entries=new Map();
  assert.equal(bytes.readUInt32LE(end),0x06054b50);
  let pos=bytes.readUInt32LE(end+16);
  assert.equal(pos+bytes.readUInt32LE(end+12),end);
  for(let n=bytes.readUInt16LE(end+10);n;n--){
    assert.equal(bytes.readUInt32LE(pos),0x02014b50);
    const offset=bytes.readUInt32LE(pos+42),size=bytes.readUInt32LE(pos+20);
    const nameLength=bytes.readUInt16LE(pos+28);
    const name=bytes.toString('utf8',pos+46,pos+46+nameLength);
    assert.equal(bytes.readUInt32LE(offset),0x04034b50);
    assert.equal(bytes.toString('utf8',offset+30,offset+30+nameLength),name);
    const start=offset+30+nameLength+bytes.readUInt16LE(offset+28);
    const compressed=bytes.subarray(start,start+size);
    const method=bytes.readUInt16LE(pos+10);
    assert.ok([0,8].includes(method));
    const content=method===8?inflateRawSync(compressed):compressed;
    assert.equal(bytes.readUInt32LE(pos+24),content.length);
    assert.equal(bytes.readUInt32LE(pos+16),crc32(content));
    assert.equal(entries.has(name),false);
    entries.set(name,content);
    pos+=46+nameLength+bytes.readUInt16LE(pos+30)+bytes.readUInt16LE(pos+32);
  }
  assert.equal(pos,end);
  return entries;
}
function sheets(file,names){
  const archive=unpack(file.bytes);
  assert.ok(archive.has('[Content_Types].xml'));
  const workbook=archive.get('xl/workbook.xml').toString();
  const links=archive.get('xl/_rels/workbook.xml.rels').toString();
  return names.map((name,i)=>{
    assert.ok(workbook.includes(`<sheet name="${name}" sheetId="${i+1}" r:id="rId${i+1}"/>`));
    const file='worksheets/sheet'+(i+1)+'.xml';
    assert.ok(links.includes(`Target="${file}"`));
    const xml=archive.get('xl/'+file).toString();
    assert.doesNotMatch(xml,/<f[ >]/);
    return [...xml.matchAll(/<row [^>]+>(.*?)<\/row>/gs)].map(([,row],r)=>
      [...row.matchAll(/<c r="([A-Z]\d+)"[^>]*>(.*?)<\/c>/gs)].map(([,ref,cell],c)=>{
        assert.equal(ref,String.fromCharCode(65+c)+(r+1));
        return cell.match(/<(?:t|v)\b[^>]*>(.*?)<\/(?:t|v)>/s)[1];
      })
    );
  });
}
const record={title:'=1+2 & <tray>',ref:'00032',brand:'Renfert',category:'Tray',categoryCode:'007',
  mnName:'Шилэн хавтан',mn:'Тайлбар',variants:[{barCode:'000100',colorCode:'A1',sizeCode:'S',weight:'3 g',unitCode:'PC'},{barCode:'000101',colorCode:'A2'}]};
test('Бараа бүртгэх separates product from variants and leaves initial stock empty',()=>{
  const files=productFiles(record);
  assert.equal(files.length,1);
  assert.equal(files[0].name,'oyudent-products.xlsx');
  const [products,variants]=sheets(files[0],['Products','Variants']);
  assert.deepEqual(products,[
    ['Code','Name','MnName','Description','CategoryCode','Brand','IsShowLanding','IsPopular','OnSale','MainImage'],
    ['00032','=1+2 &amp; &lt;tray&gt;','Шилэн хавтан','Тайлбар','007','Renfert','0','0','0','']
  ]);
  assert.deepEqual(variants,[
    ['ProductCode','Color','Size','Barcode','Images','UnitCode','Weight','FirstBalance'],
    ['00032','A1','S','000100','','PC','3 g',''],
    ['00032','A2','','000101','','','','']
  ]);
  const [legacy]=productFiles({...record,variants:undefined,barcode:'002'});
  assert.equal(sheets(legacy,['Products','Variants'])[1][1][3],'002');
});
test('A registration file cannot contain duplicate or missing codes and invalid Excel data',()=>{
  for(const patch of [{title:''},{ref:' '},{brand:''},{categoryCode:'',category:''},{title:'a\x01b'},
    {variants:[]},{variants:[{barCode:'xyz'},{barCode:' XYZ '}]},{variants:[{barCode:' '}]}]){
    assert.throws(()=>productFiles({...record,...patch}));
  }
});
test('Images ZIP contains only verified referenced photos and rejects traversal, links or altered files',async t=>{
  const dir=mkdtempSync(join(tmpdir(),'warehouse-images-'));
  t.after(()=>rmSync(dir,{recursive:true,force:true}));
  const images=[1,2,3].map(b=>Buffer.concat([Buffer.from('ffd8ff','hex'),Buffer.alloc(10,b),Buffer.from('ffd9','hex')]));
  const photos=await Promise.all(images.map(data=>storeBytes(dir,'image/jpeg',data)));
  const r={...record,photos,variants:record.variants.map(v=>({...v,photoFile:photos[1].file}))};
  const [xlsx,zip]=productFiles(r,dir);
  const [products,variants]=sheets(xlsx,['Products','Variants']);
  assert.equal(products[1][9],photos[0].file);
  assert.equal(variants[1][4],photos[1].file);
  assert.equal(variants[2][4],photos[1].file);
  assert.equal(zip.name,'oyudent-images.zip');
  const stored=unpack(zip.bytes);
  assert.equal(stored.size,2);
  assert.deepEqual(stored.get(photos[0].file),images[0]);
  assert.deepEqual(stored.get(photos[1].file),images[1]);
  assert.throws(()=>productFiles({...r,photos:[photos[0]]},dir),/saved photo/);
  assert.throws(()=>productFiles({...r,photos:[{file:'../Products.json'},...photos]},dir),/saved photo/);
  const file=join(dir,'Photos',photos[1].file);
  writeFileSync(file,images[0]);
  assert.throws(()=>productFiles(r,dir),/missing or changed/);
  if(process.platform!=='win32'){
    const moved=join(dir,'outside.jpg');
    writeFileSync(file,images[1]);
    renameSync(file,moved);
    symlinkSync(moved,file);
    assert.throws(()=>productFiles(r,dir),/missing or changed/);
  }
});
