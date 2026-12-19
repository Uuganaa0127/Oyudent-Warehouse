// Process box pictures on the device. The share target is selected by the worker.
(() => {
  const jpeg = canvas => new Promise((resolve, reject) =>
    canvas.toBlob(blob => blob ? resolve(blob) : reject(new Error('JPEG')), 'image/jpeg', 0.92));
  const load = async blob => {
    const image = new Image();
    const url = URL.createObjectURL(blob);
    try {
      image.src = url;
      await image.decode();
      return image;
    } finally {
      URL.revokeObjectURL(url);
    }
  };
  const file = (bytes, i) => new File([bytes], 'box-' + (i + 1) + '.jpg', {type:'image/jpeg'});
  window.oyudentBoxCamera = navigator.maxTouchPoints > 0;
  window.oyudentBoxCanShare = !!(navigator.share && navigator.canShare?.({files:[file(new Uint8Array([1]),0)]}));
  window.oyudentBoxPhotos = (camera, limit) => new Promise((resolve, reject) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = 'image/*';
    if (camera) input.setAttribute('capture','environment');
    else input.multiple = true;
    input.oncancel = () => resolve([]);
    input.onchange = async () => {
      try {
        const files = Array.from(input.files);
        if (files.length > limit) throw new Error('limit');
        const photos = [];
        for (const f of files) {
          if (f.size > 20 * 1024 * 1024 || !/^image\/(jpe?g|png|webp|heic|heif|avif)$/i.test(f.type)) throw new Error('format');
          const image = await load(f);
          const ratio = Math.min(1,1600 / Math.max(image.width, image.height));
          const canvas = document.createElement('canvas');
          canvas.width = Math.max(1,Math.round(image.width*ratio));
          canvas.height = Math.max(1,Math.round(image.height*ratio));
          const ctx = canvas.getContext('2d');
          ctx.fillStyle = 'white';
          ctx.fillRect(0,0,canvas.width,canvas.height);
          ctx.drawImage(image,0,0,canvas.width,canvas.height);
          photos.push(new Uint8Array(await (await jpeg(canvas)).arrayBuffer()));
        }
        resolve(photos);
      } catch (e) { reject(e); }
    };
    input.click();
  });

  window.oyudentBoxBarcode = async photos => {
    const codes = new Set();
    for (const pic of photos) {
      try {
        const image = await load(file(pic,0));
        const value = new ZXing.BrowserMultiFormatReader().decode(image).getText().trim();
        if (/^[A-Za-z0-9._-]{4,80}$/.test(value)) codes.add(value);
      } catch (_) { /* The original photos still reach the reviewer. */ }
    }
    return codes.size === 1 ? [...codes][0] : '';
  };

  window.oyudentBoxSend = async (message, photos, share) => {
    const files = photos.map(file);
    if (share) {
      const payload = { title:'Барааны хүсэлт', text:message, files };
      if (!navigator.canShare?.(payload)) return 'unsupported';
      try {
        await navigator.share(payload);
        return 'shared';
      } catch (e) {
        if (e.name === 'AbortError') return 'cancel';
        throw e;
      }
    }
    // One printable image, including the request text, for desktop messaging apps.
    const canvas = document.createElement('canvas');
    const ctx = canvas.getContext('2d');
    const lines = message.split('\n').flatMap(s => Array.from(s).join('').match(/.{1,52}/gu) || ['']);
    const top = 54 + lines.length * 42;
    const cols = files.length > 1 ? 2 : 1;
    canvas.width = cols * 1632;
    canvas.height = top + Math.ceil(files.length / cols) * 1632;
    ctx.fillStyle = 'white';
    ctx.fillRect(0,0,canvas.width,canvas.height);
    ctx.fillStyle = '#103936';
    ctx.font = 'bold 32px sans-serif';
    lines.forEach((line,i)=>ctx.fillText(line,24,50+i*42,canvas.width-48));
    for (let i=0;i<files.length;i++) {
      const image=await load(files[i]);
      const scale=Math.min(1600/image.width,1600/image.height);
      const w=image.width*scale,h=image.height*scale;
      ctx.drawImage(image,(i%cols)*1632+(1632-w)/2,top+Math.floor(i/cols)*1632+(1632-h)/2,w,h);
    }
    const a = document.createElement('a');
    a.href = URL.createObjectURL(await jpeg(canvas));
    a.download = 'oyudent-request-' + Date.now() + '.jpg';
    a.click();
    setTimeout(()=>URL.revokeObjectURL(a.href), 60000);
    return 'download';
  };
})();
