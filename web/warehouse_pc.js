(() => {
  'use strict';
  const start = '/warehouse-pc';
  let active;
  window.oyudentPC = signedIn => {
    if (active) return active;
    const dlg = document.createElement('dialog');
    dlg.className = 'warehouse-pc';
    dlg.setAttribute('aria-label','Бараа · Warehouse AI');
    dlg.innerHTML = `
      <header>
        <button type="button" class="pc-return" autofocus><span aria-hidden="true">←</span> Бараа</button>
        <strong>Warehouse AI</strong>
        <button type="button" class="pc-count">CSV тооллого</button>
        <button type="button" class="pc-close" aria-label="Хаах">×</button>
      </header>
      <div class="pc-wait">
        <p role="status">Энэ компьютер дээр нээж байна…</p>
        <button type="button" hidden>Дахин оролдох</button>
      </div>
      <iframe title="Warehouse AI" referrerpolicy="origin" allow="clipboard-read; clipboard-write" hidden></iframe>`;
    const frame = dlg.querySelector('iframe');
    const wait = dlg.querySelector('.pc-wait');
    const retry = wait.querySelector('button');
    let origin, dirty = false, resolve;
    active = new Promise(done => { resolve = done; });
    const controller = new AbortController();
    function exit(id) {
      if (dirty && !window.confirm('Хадгалаагүй өөрчлөлт байна. Хаах уу?')) return;
      controller.abort();
      window.removeEventListener('message', receive);
      dlg.close();
      dlg.remove();
      active = undefined;
      resolve(id || null);
    }
    function receive(e) {
      if (!origin || e.origin !== origin || e.source !== frame.contentWindow) return;
      if (e.data?.type === 'oyudent-dirty') dirty = e.data.dirty === true;
      if (e.data?.type !== 'oyudent-product-draft' || typeof e.data.id !== 'string' ||
          !/^[a-zA-Z0-9_-]{1,96}$/.test(e.data.id) || dirty) return;
      if (!signedIn) {
        window.alert('Ноорог энэ компьютер дээр хадгалагдсан. Бүртгэхийн тулд нэвтэрч Бараа → Warehouse AI цэснээс нооргоо нээнэ үү.');
        return;
      }
      exit(e.data.id);
    }
    async function load() {
      wait.querySelector('p').textContent = 'Энэ компьютер дээр нээж байна…';
      retry.hidden = true;
      try {
        const r = await fetch(start, {method:'POST', headers:{'X-Warehouse-PC':'1'}, signal:controller.signal});
        const info = await r.json();
        if (!r.ok || !/^http:\/\/127\.0\.0\.1:\d+$/.test(info.origin)) throw Error(info.error || '');
        origin = info.origin;
        frame.onload = () => { wait.hidden = true; frame.hidden = false; };
        frame.src = origin + '/';
      } catch (error) {
        wait.querySelector('p').textContent = 'Warehouse AI-г нээж чадсангүй. ' +
          (error instanceof SyntaxError ? 'Агуулахын компьютерын хувилбарыг ажиллуулна уу.' : error.message);
        retry.hidden = false;
      }
    }
    window.addEventListener('message', receive);
    dlg.oncancel = e => { e.preventDefault(); exit(); };
    dlg.querySelector('.pc-count').onclick = () => window.oyudentCount();
    dlg.querySelector('.pc-close').onclick = dlg.querySelector('.pc-return').onclick = () => exit();
    retry.onclick = load;
    document.body.appendChild(dlg);
    dlg.showModal();
    load();
    return active;
  };
})();
