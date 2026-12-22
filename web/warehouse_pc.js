(() => {
  'use strict';
  const names = {model:'Орчуулгын загвар',terms:'Нэр томьёо',learning:'AI сургалт ба засвар',
    brand:'Брэндээр импортлох',pdf:'PDF-ээс авах',crop:'Зураг тайрах',search:'Бараа хайх',
    export:'Файл экспортлох',spell:'Зөв бичих дүрэм'};
  let active = false;
  // Only open the requested utility. The product and the unsaved form stay in Flutter.
  window.oyudentProductTool = async (branch,tool,payload) => {
    if (active || !Object.hasOwn(names,tool)) return null;
    active = true;
    try {
      const data = JSON.parse(payload);
      const r = await fetch('/warehouse-pc?branch='+encodeURIComponent(branch),{
        method:'POST',headers:{'X-Warehouse-PC':'1'},signal:AbortSignal.timeout(20000)
      });
      const {origin} = await r.json();
      if(!r.ok || !/^http:\/\/127\.0\.0\.1:\d+$/.test(origin))throw Error('PC service unavailable');
      const dialog = document.createElement('dialog');
      dialog.className = 'product-utility';
      dialog.dataset.tool = tool;
      dialog.setAttribute('aria-label',names[tool]);
      dialog.innerHTML = '<header><strong></strong><button autofocus aria-label="Хаах">×</button></header>'+
        '<p role="status">Ачаалж байна…</p><iframe referrerpolicy="origin" allow="clipboard-read; clipboard-write" hidden></iframe>';
      const frame = dialog.querySelector('iframe');
      frame.title = dialog.querySelector('strong').textContent = names[tool];
      document.body.append(dialog);
      dialog.showModal();
      return await new Promise((resolve,reject) => {
        let ready = false;
        const timer = setTimeout(()=>finish(null,true),20000);
        function finish(result,failed=false) {
          clearTimeout(timer);
          window.removeEventListener('message',receive);
          dialog.close();
          dialog.remove();
          if(failed)reject(Error('PC utility unavailable'));
          else resolve(result ? JSON.stringify(result) : null);
        }
        function receive(e) {
          if(e.source!==frame.contentWindow || e.origin!==origin)return;
          if(!ready && e.data?.type==='oy-tool-ready') {
            ready = true;
            clearTimeout(timer);
            dialog.querySelector('p').hidden = true;
            frame.hidden = false;
            frame.contentWindow.postMessage({type:'product-tool',tool,data},origin);
          } else if(ready && e.data?.type==='oy-tool-result')finish(e.data.result);
        }
        dialog.querySelector('button').onclick = ()=>finish(null);
        dialog.oncancel = e=>{e.preventDefault();finish(null)};
        window.addEventListener('message',receive);
        frame.src = origin+'/';
      });
    } finally {active = false;}
  };
})();
