import {spawnSync} from 'node:child_process';
import {trainingPython} from '../../training.mjs';

// Tokenizer and inference protocol tests stub the ML packages. They can run
// on a normal Python 3 interpreter, even on a PC without CUDA or Unsloth.
export function dryRunPython(){
  const installed=trainingPython();
  if(installed)return installed;
  const python=process.platform==='win32'?'python':'python3';
  const probe=spawnSync(python,['-I','-B','-c','import sys; print(sys.executable)'],{
    timeout:5000,encoding:'utf8',windowsHide:true
  });
  return probe.status===0?probe.stdout.trim():'';
}
