import test from 'node:test';
import assert from 'node:assert/strict';
import {EventEmitter} from 'node:events';
import {PassThrough} from 'node:stream';
import {mkdtempSync,mkdirSync,writeFileSync,rmSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {makeWarehouse} from '../warehouse.mjs';
import {portableModels,release} from '../portable.mjs';

const install={size:'8b',confirmed:true};
function fixture(t,available=true){
  const dir=mkdtempSync(join(tmpdir(),'oy-installer-'));
  const root=join(dir,'runtime','translator');
  const jobs=[],activity=[];
  const launch=(exe,args,opts)=>{
    const io=Object.assign(new EventEmitter(),{
      stdin:new PassThrough(),stdout:new PassThrough(),stderr:new PassThrough(),
      exe,args,opts,
      finish(code,size){
        if(size){
          mkdirSync(root,{recursive:true});
          writeFileSync(join(root,release+'.ready'),portableModels[size].hash+'\n');
        }
        io.stdin.end();io.stdout.end();io.stderr.end();io.emit('close',code);
      }
    });
    jobs.push(io);
    return io;
  };
  const open=()=>makeWarehouse(dir,undefined,{
    control:{pause:()=>activity.push('pause'),resume:()=>activity.push('resume')},
    pc:{probe:()=>({gpu:{name:'NVIDIA GeForce RTX 3060',total:12288,free:9000},vulkan:true})},
    installer:{available,root,launch}
  });
  const app=open();
  t.after(()=>{app.shutdown();rmSync(dir,{recursive:true,force:true})});
  return {app,jobs,activity,dir,open};
}

test('Setup needs AI, internet, explicit consent and an exact size. Windows requirement cannot be overridden from the UI',async t=>{
  const {app,jobs}=fixture(t);
  await assert.rejects(app.act('installTranslator',install),/Интернэт/);
  await app.act('pcSettings',{ai:true,internet:false});
  await assert.rejects(app.act('installTranslator',install),/Интернэт/);
  await app.act('pcSettings',{ai:false,internet:true});
  await assert.rejects(app.act('installTranslator',install),/AI/);
  await app.act('pcSettings',{ai:true,internet:true});
  for(const request of [{size:'8b'}, {size:'4b',confirmed:1}, {confirmed:true}, {...install,size:'8b --extra'}, {...install,size:['4b']}])
    await assert.rejects(app.act('installTranslator',request),/4B/);
  assert.equal(jobs.length,0);
  const other=fixture(t,false);
  await other.app.act('pcSettings',{ai:true,internet:true});
  assert.equal(other.app.state().installer.available,false);
  await assert.rejects(other.app.act('installTranslator',{...install,available:true}),/Windows/);
  assert.equal(other.jobs.length,0);
});

test('Only bundled Node and pinned size are used, progress is sanitized, completion restarts once, and relaunch never downloads',async t=>{
  const {app,jobs,activity,dir,open}=fixture(t);
  await app.act('pcSettings',{ai:true,internet:true});
  const setup=await app.act('installTranslator',{...install,path:'bad',node:'bad'});
  assert.equal(setup.running,true);assert.equal(setup.state,'installing');
  const io=jobs[0];
  assert.equal(io.exe,process.execPath);
  assert.deepEqual(io.args,[join(import.meta.dirname,'..','translator.mjs'),'--install','8b']);
  assert.equal(io.opts.env.OY_PC_DATA,dir);
  assert.equal(io.opts.env.OY_MANAGED_SETUP,'1');
  assert.ok(Object.keys(io.opts.env).every(k=>!/TOKEN|PASSWORD|KEY|NODE_OPTIONS|SECRET|PROXY/i.test(k)));
  assert.equal(io.opts.windowsHide,true);assert.ok(!io.opts.shell);
  assert.deepEqual(activity,['resume','pause']);
  io.stdout.write('Downloading '+portableModels['8b'].file+'\n');
  io.stderr.write('#### 43.2%\nSensitive output\n');
  assert.match((await app.act('installer')).message,/8B.*43%/);
  assert.ok(!JSON.stringify(app.state()).includes('Sensitive output'));
  await assert.rejects(app.act('installTranslator',install),/Wait/);
  await assert.rejects(app.act('pcSettings',{ai:false,internet:false}),/Wait/);
  await assert.rejects(app.act('train',{confirmed:true}),/Wait/);
  assert.equal(jobs.length,1);
  io.finish(0,'8b');
  const done=(await app.act('learning')).installer;
  assert.equal(done.state,'completed');assert.equal(done.installed,true);
  assert.match(app.state().provider,/8B/);
  assert.deepEqual(activity,['resume','pause','resume']);
  app.shutdown();
  const reopened=open();
  assert.equal(reopened.state().installer.installed,true);
  assert.equal(reopened.state().installer.size,'8b');
  assert.equal(jobs.length,1);
  reopened.shutdown();
});

test('Bad exit, missing marker, cancellation and close never falsely report a successful install',async t=>{
  const {app,jobs,activity}=fixture(t);
  await app.act('pcSettings',{ai:true,internet:true});
  await app.act('installTranslator',install);
  jobs[0].finish(0);
  assert.equal(app.state().installer.state,'failed');
  await app.act('installTranslator',install);
  jobs[1].stderr.write('Translator: SHA-256 mismatch. Discarded some path\n');
  jobs[1].finish(1);
  assert.equal(app.state().installer.state,'failed');
  assert.match(app.state().installer.message,/баталгаажаагүй/);
  await app.act('installTranslator',install);
  await app.act('cancelInstall');
  assert.equal(jobs[2].stdin.writableEnded,true);
  jobs[2].finish(1);
  assert.equal(app.state().installer.state,'cancelled');
  await app.act('installTranslator',install);
  app.shutdown();
  assert.equal(jobs[3].stdin.writableEnded,true);
  jobs[3].finish(null);
  assert.equal(activity.at(-1),'pause');
});
