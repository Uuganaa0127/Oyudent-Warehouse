import {test} from 'node:test';
import assert from 'node:assert/strict';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {mkdtempSync,rmSync} from 'node:fs';
import {makeWarehouse} from '../warehouse.mjs';
import {labelFields} from '../public/label-data.js';
test('offline label reading only receives a verified attached image and never writes a product', async t=>{
 const dir=mkdtempSync(join(tmpdir(),'label-'));
 const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=','base64');
 const app=makeWarehouse(dir,()=>assert.fail('unexpected inference'),{labelOCR:async bytes=>{
   assert.deepEqual(bytes,png);return {text:'Product name: Composite resin\nREF: A-071/2 LOT 45G EXP 2028-03'};
 }});
 t.after(()=>{app.shutdown();rmSync(dir,{recursive:true,force:true})});
 assert.equal(app.state().pc.ai,false);
 assert.equal(app.state().pc.internet,false);
 await assert.rejects(app.act('readLabel',{file:'../Products.json'}),/attached photo/);
 const p=await app.upload('image/png',png);
 const result=await app.act('readLabel',{file:p.file});
 assert.equal(labelFields(result.text).ref,'A-071/2');
 assert.equal(app.state().records.length,0);
});
