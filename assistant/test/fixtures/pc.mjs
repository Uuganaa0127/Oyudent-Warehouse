import {makeWarehouse as build} from '../../warehouse.mjs';
export * from '../../warehouse.mjs';

// The original integration suites exercise explicitly enabled, supported PCs
// with fake network and inference clients. Other tests use the real defaults.
export function makeWarehouse(dir,call,deps={}){
  return build(dir,call,{
    pc:{
      probe:()=>({gpu:{name:'NVIDIA GeForce RTX 3060',total:12288,free:8000,driver:'test'},vulkan:true}),
      defaults:{ai:true,internet:true}
    },
    ...deps
  });
}
