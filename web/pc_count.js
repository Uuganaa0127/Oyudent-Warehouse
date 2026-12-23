// Local inventory reconciliation. Stock and drafts live only in this dialog or in user-selected files.
(() => {
  'use strict';
  const legacyHeader = ['Эх сурвалж', 'Салбар', 'Бараа', 'Хувилбар', 'SKU', 'Баркод',
    'Агуулах', 'Тавиур', 'Лот', 'Нэхэмжлэхийн дугаар', 'Дуусах огноо', 'Үлдэгдэл'];
  const stockHeader = [...legacyHeader, 'Барааны ID', 'REF'];
  const countHeader = ['Тоолсон', 'Тоолсон дуусах огноо', 'Тоолсон огноо'];
  const reportHeader = ['Салбар', 'Огноо', 'Бараа', 'SKU', 'Баркод', 'Хувилбар', 'Лот',
    'Нэхэмжлэхийн дугаар', 'Системийн дуусах огноо', 'Тоолсон дуусах огноо',
    'Агуулах', 'Тавиур', 'Систем', 'Тоолсон', 'Зөрүү'];
  const maxBytes = 16 * 1024 * 1024;
  const fail = message => { throw new Error(message); };

  // The Flutter export quotes every field, including multiline product names, and
  // prefixes formula-like cells with an apostrophe. Restore only that prefix.
  function readCSV(text) {
    const rows = [];
    let row = [], field = '', quoted = false, ended = false;
    text = text.replace(/^\uFEFF/, '');
    if (/[\x00-\x08\x0b\x0c\x0e-\x1f\ufffd]/.test(text)) fail('UTF-8 кодчилолтой CSV файл сонгоно уу.');
    for (let i = 0; i <= text.length; i++) {
      const c = text[i];
      if (quoted) {
        if (c === undefined) fail('CSV файлын хашилт дутуу байна.');
        if (c !== '"') field += c;
        else if (text[i+1] === '"') { field += '"'; i++; }
        else { quoted = false; ended = true; }
      } else if (c === ',' || c === '\r' || c === '\n' || c === undefined) {
        if (row.length >= stockHeader.length + countHeader.length) fail('CSV файлын баганын тоо буруу байна.');
        row.push(field.replace(/^'(?=\s*[=+@-])/, ''));
        field = ''; ended = false;
        if (c === ',') continue;
        if (c === '\r' && text[i+1] === '\n') i++;
        if (row.length !== 1 || row[0] !== '') rows.push(row);
        if (rows.length > 50001) fail('Нэг удаад 50,000 хүртэл мөр оруулна уу.');
        row = [];
      } else if (ended || (c === '"' && field)) {
        fail('CSV файлын хашилт эсвэл таслалыг шалгана уу.');
      } else if (c === '"') quoted = true;
      else field += c;
      if (field.length > 32768) fail('CSV файлд хэт урт утга байна.');
    }
    return rows;
  }

  function dateInfo(value) {
    if (!value.trim()) return {text: '', day: null};
    const m = /^([1-9]\d{3})-(\d{1,2})(?:-(\d{1,2}))?$/.exec(value.trim());
    if (!m) fail('Огноог ЖЖЖЖ-СС эсвэл ЖЖЖЖ-СС-ӨӨ хэлбэрээр оруулна уу.');
    const year = +m[1], month = +m[2];
    const last = new Date(Date.UTC(year, month, 0)).getUTCDate();
    const day = m[3] ? +m[3] : last;
    if (!month || month > 12 || !day || day > last) fail('Дуусах огноо буруу байна.');
    const time = Date.UTC(year, month-1, day);
    return {text: new Date(time).toISOString().slice(0, m[3] ? 10 : 7), day: time / 86400000};
  }
  function today() {
    const now = new Date();
    return Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) / 86400000;
  }
  function countValue(value, expiry, at = new Date().toISOString()) {
    if (!/^\d{1,15}$/.test(value.trim())) fail('Тоолсон ширхгийг 0 буюу эерэг бүхэл тоогоор оруулна уу.');
    const stamp = new Date(at);
    if (!Number.isFinite(stamp.valueOf()) || stamp.toISOString() !== at) fail('Тоолсон огноо буруу байна.');
    return {value: Number(value), expiry: dateInfo(expiry).text, at};
  }
  function importFile(text) {
    const [header, ...lines] = readCSV(text);
    const matches = schema => header?.length === schema.length && schema.every((key, i) => header[i] === key);
    const schema = [stockHeader, legacyHeader].find(cols => matches(cols) || matches([...cols, ...countHeader]));
    if (!schema) fail('Тойм цэснээс татсан үлдэгдлийн CSV эсвэл тооллогын ноорог сонгоно уу.');
    const draft = header.length > schema.length;
    if (!lines.length) fail('Файлд тоолох бараа алга.');
    const branch = lines[0][1]?.trim();
    if (!branch || /[\r\n\t]/.test(branch)) fail('Салбарын нэр дутуу эсвэл буруу байна.');
    const rows = lines.map((fields, index) => {
      try {
        if (fields.length !== header.length || fields[0] !== 'API') fail('Мөрийн бүтэц эсвэл эх сурвалж буруу байна.');
        if (fields[1].trim() !== branch) fail('Нэг салбарын үлдэгдэл сонгоно уу. Өөр салбарын мөр байна.');
        if (!fields[2].trim()) fail('Барааны нэр дутуу байна.');
        if (!/^-?\d{1,15}(?:\.\d{1,16})?$/.test(fields[11])) fail('Үлдэгдлийг шалгана уу.');
        const date = dateInfo(fields[10]);
        const stock = fields.slice(0, schema.length);
        stock[1] = branch;
        stock[10] = date.text;
        const values = fields.slice(schema.length);
        const count = draft && values.some(Boolean) ? countValue(...values) : null;
        const codes = [stock[3], stock[4], stock[5], stock[13]].filter(Boolean);
        const search = [...stock.slice(2, 11), stock[13], ...codes.map(compact)].join(' ').toLowerCase();
        return {stock, count, index, day: date.day, search};
      } catch (e) {
        fail(`${index+2}-р мөр · ${e.message}`);
      }
    });
    return {branch, rows, draft};
  }
  function compact(value) {
    return value.replace(/[\s._/‐‑–—-]+/g, '');
  }
  // Only the presentation is grouped. Every lot/shelf keeps its own editable
  // row, including duplicates. Old downloads have no stable product IDs.
  function groupProducts(rows) {
    const groups = new Map();
    for (const row of rows) {
      const s = row.stock;
      const key = s[12]?.trim() ? 'id:' + s[12].trim()
        : 'name:' + s[2].trim().replace(/\s+/g, ' ').toLowerCase();
      if (!groups.has(key)) groups.set(key, {key, name: s[2], rows: []});
      groups.get(key).rows.push(row);
    }
    return [...groups.values()];
  }

  // Keep fractional system balances exact when comparing them with piece counts.
  function quantityText(raw) {
    return raw.includes('.') ? raw.replace(/0+$/, '').replace(/\.$/, '') : raw;
  }
  function difference({stock, count}) {
    if (!count) return '';
    const quantity = stock[11], scale = quantity.split('.')[1]?.length || 0;
    const delta = BigInt(count.value) * 10n ** BigInt(scale) - BigInt(quantity.replace('.', ''));
    if (!scale) return String(delta);
    const digits = String(delta < 0n ? -delta : delta).padStart(scale + 1, '0');
    return (delta < 0n ? '-' : '') + digits.slice(0, -scale) + ('.' + digits.slice(-scale)).replace(/\.?0+$/, '');
  }
  function changed(row) {
    return !!row.count && (difference(row) !== '0' || row.count.expiry !== row.stock[10]);
  }
  function status(row, day) {
    const positive = Number(row.stock[11]) > 0;
    const days = row.day === null ? null : row.day - day;
    return {
      empty: !positive, low: positive && Number(row.stock[11]) <= 5,
      expired: positive && days !== null && days < 0,
      soon: positive && days !== null && days >= 0 && days <= 30,
      missing: positive && days === null,
    };
  }
  function filter(rows, query, view, day = today()) {
    const input = query.toLowerCase().trim();
    const prefix = /^(ref|sku)(?:\s*[:#]\s*|\s+)(\S+)/.exec(input);
    const codeFilter = prefix && compact(prefix[2]);
    const terms = (prefix ? input.slice(prefix[0].length) : input).trim()
      .split(/\s+/).map(term => [term, compact(term)]);
    return rows.filter(row => {
      if (codeFilter) {
        // Before REF was exported separately, SKU held the product reference.
        const value = prefix[1] === 'sku' ? row.stock[4] : row.stock[13] || row.stock[4];
        if (!compact(value).toLowerCase().includes(codeFilter)) return false;
      }
      if (!terms.every(([term, code]) => row.search.includes(term) ||
          (code && code !== term && row.search.includes(code)))) return false;
      switch (view) {
        case 'all': return true;
        case 'pending': return !row.count;
        case 'counted': return !!row.count;
        case 'changed': return changed(row);
        default: return status(row, day)[view] === true;
      }
    });
  }
  function csvCell(value) {
    const s = String(value);
    return '"' + (/^\s*[=+@-]/.test(s) ? "'" : '') + s.replaceAll('"', '""') + '"';
  }
  function exportCSV(rows, draft) {
    const legacy = rows[0]?.stock.length === legacyHeader.length;
    const schema = legacy ? legacyHeader : stockHeader;
    const lines = [draft ? [...schema, ...countHeader] : [...reportHeader, ...schema.slice(12)]];
    for (const {stock: s, count: c} of rows) {
      if (draft) lines.push([...s, c?.value ?? '', c?.expiry ?? '', c?.at ?? '']);
      else if (c) lines.push([s[1], c.at, s[2], s[4], s[5], s[3], s[8], s[9], s[10], c.expiry,
        s[6], s[7], s[11], c.value, difference({stock: s, count: c}), ...s.slice(12)]);
    }
    return '\uFEFF' + lines.map(row => row.map(csvCell).join(',')).join('\r\n') + '\r\n';
  }
  if (typeof window === 'undefined') {
    module.exports = {quantityText, stockHeader, importFile, readCSV, exportCSV, dateInfo, countValue, difference, changed, filter, groupProducts};
    return;
  }

  window.oyudentCount = () => {
    if (document.getElementById('oy-count')) return;
    const dialog = document.createElement('dialog');
    dialog.id = 'oy-count';
    dialog.className = 'oy-count';
    dialog.setAttribute('aria-labelledby', 'oc-title');
    dialog.innerHTML = `
      <header><div><h2 id="oc-title">CSV тооллого</h2><span id="oc-branch">Зөвхөн энэ компьютер дээр</span></div>
        <button class="oc-close" aria-label="Хаах">×</button></header>
      <input id="oc-file" type="file" accept=".csv,text/csv" hidden>
      <div class="oc-intro">
        <svg viewBox="0 0 24 24" width="38" height="38" fill="none" stroke="currentColor" stroke-width="1.6" aria-hidden="true">
          <rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 9h18M3 14h18M10 9v11"/>
        </svg>
        <h3>Нэг салбарын үлдэгдэл оруулах</h3>
        <p>Тойм хэсгээс салбарынхаа үлдэгдлийг CSV файлаар татаж оруулна уу. Үргэлжлүүлж тоолох бол өмнө хадгалсан нооргоо нээнэ үү.</p>
        <button class="oc-primary" id="oc-open" autofocus>CSV эсвэл ноорог нээх</button>
        <small>Файлыг серверт илгээхгүй. Системийн үлдэгдэл өөрчлөгдөхгүй.</small>
      </div>
      <div id="oc-error" role="alert"></div>
      <div class="oc-work" hidden>
        <div class="oc-tools">
          <input id="oc-search" type="search" placeholder="Нэр, хувилбар, REF, SKU, баркод, лот, тавиур, нэхэмжлэх…" aria-label="Бараа хайх" autocomplete="off">
          <select id="oc-filter" aria-label="Бараа шүүх">
            <option value="all">Бүх бараа</option><option value="pending">Тоолоогүй</option>
            <option value="counted">Тоолсон</option><option value="changed">Зөрүүтэй</option>
            <option value="low">Бага үлдэгдэл ≤ 5</option><option value="empty">Үлдэгдэлгүй</option>
            <option value="soon">30 хоногт дуусах</option><option value="expired">Хугацаа хэтэрсэн</option>
            <option value="missing">Огноогүй</option>
          </select>
          <button id="oc-replace">Файл солих</button>
        </div>
        <div class="oc-stat" role="status" aria-atomic="true">
          <span>Тоолсон<b id="oc-progress"></b></span>
          <span>Үлдсэн<b id="oc-pending"></b></span>
          <span>Зөрүүтэй<b id="oc-changed"></b></span>
          <progress aria-label="Тооллогын явц"></progress>
        </div>
        <div class="oc-list">
          <div class="oc-guide">Барааг нээгээд хувилбар, тавиур, лотоо сонгож тоолно уу.</div>
          <div id="oc-rows"></div>
        </div>
        <div class="oc-pages"><span id="oc-range" role="status"></span>
          <button id="oc-prev" aria-label="Өмнөх хуудас">‹</button>
          <button id="oc-next" aria-label="Дараагийн хуудас">›</button></div>
        <footer><p>Нооргоор тооллогоо үргэлжлүүлнэ. Тайланд зөвхөн тоолсон мөрүүд орно.</p>
          <button id="oc-save">Ноорог хадгалах</button>
          <button id="oc-report" class="oc-primary">Тайлан татах</button>
        </footer>
      </div>
      <dialog id="oc-editor" aria-labelledby="oc-item">
        <form autocomplete="off">
          <h3 id="oc-item"></h3><p id="oc-detail"></p>
          <label>Тоолсон ширхэг<input id="oc-pieces" name="pieces" inputmode="numeric" maxlength="15" required autofocus></label>
          <label>Дуусах огноо <small>Заавал биш</small>
            <input name="expiry" placeholder="ЖЖЖЖ-СС эсвэл ЖЖЖЖ-СС-ӨӨ" maxlength="10"></label>
          <span id="oc-delta" role="status"></span>
          <span role="alert"></span>
          <div class="oc-actions"><button type="button" id="oc-undo">Арилгах</button>
            <button type="button" id="oc-cancel">Болих</button>
            <button class="oc-primary">Хадгалах</button></div>
        </form>
      </dialog>`;
    const el = selector => dialog.querySelector(selector);
    const text = (selector, value) => { el(selector).textContent = value; };
    const editor = el('#oc-editor'), form = el('form'), file = el('#oc-file');
    const search = el('#oc-search'), select = el('#oc-filter'), pageSize = 30;
    const {pieces, expiry} = form.elements;
    const expanded = new Map();
    let book, visible = [], selected, page = 0, dirty = false;
    const allowDiscard = () => !dirty || window.confirm('Хадгалаагүй тооллого устна. Үргэлжлүүлэх үү?');
    const warn = event => {
      if (dirty) { event.preventDefault(); event.returnValue = ''; }
    };
    function close() {
      if (!allowDiscard()) return;
      dialog.close();
    }
    dialog.oncancel = event => { event.preventDefault(); close(); };
    el('.oc-close').onclick = close;
    window.addEventListener('beforeunload', warn);
    dialog.onclose = () => {
      window.removeEventListener('beforeunload', warn);
      book = selected = null;
      visible = [];
      dialog.remove();
    };
    el('#oc-open').onclick = el('#oc-replace').onclick = () => file.click();
    file.onchange = async () => {
      const source = file.files[0];
      file.value = '';
      if (!source) return;
      text('#oc-error', '');
      el('#oc-open').disabled = el('#oc-replace').disabled = true;
      try {
        if (source.size > maxBytes * 2) fail('32 МБ хүртэлх CSV файл сонгоно уу.');
        const next = importFile(await source.text());
        if (!next.draft && source.size > maxBytes) fail('Үлдэгдлийн файл 16 МБ-аас их байна. Хяналт цэсэнд шүүж цөөн мөр татна уу.');
        if (!dialog.open || editor.open || !allowDiscard()) return;
        if (book && book.branch !== next.branch &&
            !window.confirm('Салбар солих уу? ' + book.branch + ' → ' + next.branch)) return;
        selected = null;
        book = next;
        expanded.clear();
        dirty = false;
        text('#oc-branch', book.branch + ' · ' + (book.draft ? 'Ноорог' : 'Үлдэгдэл') + ' · Зөвхөн энэ компьютер');
        el('.oc-intro').hidden = true;
        el('.oc-work').hidden = false;
        search.value = '';
        select.value = 'all';
        refresh();
        search.focus();
      } catch (e) {
        text('#oc-error', e.message || 'Файл уншиж чадсангүй.');
      } finally {
        el('#oc-open').disabled = el('#oc-replace').disabled = false;
      }
    };

    function rowButton(row, day) {
      const button = document.createElement('button');
      button.className = 'oc-grid oc-row';
      button.dataset.row = row.index;
      const s = row.stock, c = row.count, state = status(row, day);
      button.dataset.status = !c ? 'pending' : changed(row) ? 'changed' : 'done';
      function cell(label, value, detail, tone) {
        const span = document.createElement('span');
        span.dataset.label = label;
        span.textContent = value;
        if (tone) span.className = tone;
        if (detail) {
          const sub = document.createElement('small');
          sub.textContent = detail;
          span.appendChild(sub);
        }
        button.appendChild(span);
      }
      cell('Хувилбар', s[3] || 'Үндсэн', codesFor(s));
      cell('Байршил', [s[6], s[7]].filter(Boolean).join(' · ') || '—',
        [s[8] && 'Лот ' + s[8], s[9] && 'Нэхэмжлэх № ' + s[9]].filter(Boolean).join(' · '));
      cell('Дуусах', s[10] || '—', c && c.expiry !== s[10] ? 'Тоолсон ' + (c.expiry || '—') :
        state.expired ? 'Хэтэрсэн' : state.soon ? '30 хоногт' : '', state.expired ? 'oc-red' : state.soon ? 'oc-gold' : '');
      cell('Систем', quantityText(s[11]), state.low ? 'Бага' : '', state.low ? 'oc-gold' : '');
      cell('Тоолсон', c ? c.value : 'Тоолох', '', 'oc-green');
      const delta = difference(row);
      cell('Зөрүү', c ? (Number(delta) > 0 ? '+' : '') + delta : '—', '', changed(row) ? 'oc-red' : '');
      button.onclick = () => edit(row);
      return button;
    }
    function codesFor(s) {
      const ref = s[13] || (s.length === legacyHeader.length ? s[4] : '');
      return [ref && 'REF ' + ref, s[4] && s[4] !== ref && 'SKU ' + s[4], s[5]].filter(Boolean).join(' · ');
    }
    function productBlock(group, day, autoOpen) {
      const {key, name, rows} = group;
      const details = document.createElement('details');
      details.className = 'oc-product';
      details.innerHTML = '<summary><strong></strong><span class="oc-dim"></span><span class="oc-total"></span></summary>';
      const title = details.querySelector('strong');
      title.textContent = name;
      const ref = rows[0].stock[13] || rows[0].stock[4];
      if (ref && rows.every(({stock}) => (stock[13] || stock[4]) === ref)) {
        const sub = document.createElement('small');
        sub.textContent = (rows[0].stock[13] || rows[0].stock.length === legacyHeader.length ? 'REF ' : 'SKU ') + ref;
        title.append(sub);
      }
      const variants = new Set(), places = new Set();
      let counted = 0, differences = 0;
      for (const row of rows) {
        const s = row.stock;
        variants.add(JSON.stringify([s[3], s[4], s[5], s[13]]));
        if (s[6] || s[7]) places.add(JSON.stringify([s[6], s[7]]));
        if (row.count) counted++;
        if (changed(row)) differences++;
      }
      const information = [variants.size + ' хувилбар', places.size && places.size + ' байршил'];
      details.querySelector('.oc-dim').textContent = information.filter(Boolean).join(' · ');
      const total = details.querySelector('.oc-total');
      total.textContent = counted + ' / ' + rows.length + ' тоолсон';
      if (differences) total.textContent += ' · ' + differences + ' зөрүү';
      total.dataset.status = differences ? 'changed' : counted === rows.length ? 'done' : 'pending';

      // Opening a large product should not instantiate thousands of DOM nodes.
      let shown = 0;
      function show(limit) {
        const first = shown;
        if (!shown) details.insertAdjacentHTML('beforeend',
          '<div class="oc-grid oc-labels"><span>Хувилбар · REF</span><span>Байршил · Лот</span>' +
          '<span>Дуусах огноо</span><span>Систем</span><span>Тоолсон</span><span>Зөрүү</span></div>');
        while (shown < Math.min(limit, rows.length)) details.append(rowButton(rows[shown++], day));
        expanded.set(key, shown);
        if (shown < rows.length) {
          const more = document.createElement('button');
          more.className = 'oc-more';
          more.textContent = 'Дараагийн ' + Math.min(pageSize, rows.length - shown) + ' мөрийг харах';
          more.onclick = () => { more.remove(); show(shown + pageSize); };
          details.append(more);
        }
        if (first) details.querySelectorAll('.oc-row')[first].focus();
      }
      details.open = expanded.has(key) ? !!expanded.get(key) : autoOpen;
      if (details.open) show(expanded.get(key) || pageSize);
      details.ontoggle = () => {
        if (!details.isConnected) return;
        if (details.open && !shown) show(pageSize);
        expanded.set(key, details.open ? shown : 0);
      };
      return details;
    }
    function refresh(targetPage = 0) {
      page = targetPage;
      const day = today();
      visible = filter(book.rows, search.value, select.value, day);
      const counted = book.rows.reduce((n, r) => n + Number(!!r.count), 0);
      const mismatched = book.rows.reduce((n, r) => n + Number(changed(r)), 0);
      text('#oc-progress', `${counted} / ${book.rows.length}`);
      text('#oc-pending', book.rows.length-counted);
      el('progress').max = book.rows.length;
      el('progress').value = counted;
      text('#oc-changed', mismatched);
      el('#oc-report').disabled = !counted;
      const groups = groupProducts(visible);
      page = Math.min(page, Math.max(0, Math.ceil(groups.length / pageSize) - 1));
      const start = page * pageSize;
      const rows = groups.slice(start, start + pageSize);
      const target = el('#oc-rows');
      const autoOpen = !!search.value.trim() && groups.length === 1;
      target.replaceChildren(...rows.map(group => productBlock(group, day, autoOpen)));
      if (!rows.length) {
        const empty = document.createElement('p');
        empty.className = 'oc-empty';
        empty.textContent = select.value==='pending' && counted===book.rows.length
          ? 'Бүх мөрийг тооллоо. Зөрүүгээ шалгаад тайлангаа татна уу.'
          : 'Тохирох бараа олдсонгүй. Хайлтын үг, шүүлтээ шалгана уу.';
        target.appendChild(empty);
      }
      text('#oc-range', rows.length ? (start+1) + '–' + (start+rows.length) + ' / ' + groups.length +
        ' бараа · ' + visible.length + ' мөр' : '0 бараа');
      el('#oc-prev').disabled = !page;
      el('#oc-next').disabled = start + rows.length >= groups.length;
      el('.oc-list').scrollTop = 0;
    }
    search.oninput = select.onchange = () => { expanded.clear(); refresh(); };
    search.onkeydown = e => {
      if (e.key === 'Enter' && !e.isComposing && visible.length === 1) edit(visible[0],true);
    };
    el('#oc-prev').onclick = () => refresh(page-1);
    el('#oc-next').onclick = () => refresh(page+1);

    let scanning=false;
    function edit(row,fromSearch=false) {
      scanning=fromSearch;
      selected = row;
      const s = row.stock;
      text('#oc-item', s[2]);
      text('#oc-detail', [s[3], codesFor(s), s[6], s[7], s[8] && 'Лот ' + s[8], s[9] && '№ ' + s[9],
        'Систем ' + quantityText(s[11]), 'Дуусах ' + (s[10] || '—')].filter(Boolean).join(' · '));
      pieces.value = row.count?.value ?? '';
      expiry.value = row.count?.expiry ?? s[10];
      el('#oc-undo').hidden = !row.count;
      form.oninput();
      editor.showModal();
      pieces.select();
    }
    form.oninput = () => {
      text('#oc-editor [role=alert]', '');
      const value = pieces.value.trim();
      const delta = /^\d{1,15}$/.test(value) ? difference({stock: selected.stock, count: {value}}) : '—';
      text('#oc-delta', 'Зөрүү ' + delta);
    };
    function update(count) {
      selected.count = count;
      dirty = true;
      editor.close();
      if(scanning){
        search.value='';
        expanded.clear();
        refresh();
        search.focus();
        return;
      }
      const list = el('.oc-list'), top = list.scrollTop;
      refresh(page);
      list.scrollTop = top;
      const button = el(`[data-row="${selected.index}"]`);
      (button || search).focus({preventScroll: true});
    }
    form.onsubmit = event => {
      event.preventDefault();
      try { update(countValue(pieces.value, expiry.value)); }
      catch (e) { text('#oc-editor [role=alert]', e.message); }
    };
    el('#oc-cancel').onclick = () => editor.close();
    el('#oc-undo').onclick = () => {
      if (window.confirm('Энэ мөрийн тооллогыг арилгах уу?')) update(null);
    };

    function download(draft) {
      const blob = new Blob([exportCSV(book.rows, draft)], {type: 'text/csv;charset=utf-8'});
      const link = document.createElement('a');
      const branch = book.branch.replace(/[^a-zA-Z0-9а-яА-ЯёЁӨөҮү_-]+/g, '-').slice(0, 80);
      const date = new Date(today()*86400000).toISOString().slice(0, 10);
      link.download = `${draft ? 'count-draft' : 'count'}-${branch}-${date}.csv`;
      link.href = URL.createObjectURL(blob);
      dialog.appendChild(link);
      link.click();
      link.remove();
      setTimeout(() => URL.revokeObjectURL(link.href), 1000);
      if (draft) dirty = false;
    }
    el('#oc-save').onclick = () => download(true);
    el('#oc-report').onclick = () => download(false);
    document.body.appendChild(dialog);
    dialog.showModal();
  };
})();
