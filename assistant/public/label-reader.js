import {labelFields} from './label-data.js';
import {$,api,ask,busy,esc,modal,notice,popup} from './common.js';

const names={title:'Барааны нэр',brand:'Үйлдвэрлэгч',ref:'REF',barcode:'Баркод',packaging:'Савлагаа',dimensions:'Хэмжээ'};

// Local Windows OCR and manually entered transcripts use the same preview.
// Only reviewed, empty fields are eligible. Never infer a variant from a photo.
export function readProductLabel(form,photos,changed){
  popup('Шошго унших',`
    <p>Windows дээр зураг сонгож уншуулна уу. Эсвэл шошгоны бичвэрийг доор хуулж оруулна уу. Энэ үйлдэл интернэт ашиглахгүй.</p>
    ${photos.length?`<div class="row">${photos.map((p,i)=>`<button type="button" data-label-photo="${i}" aria-label="Зураг ${i+1} унших">
      <img width="72" height="72" alt="Зураг ${i+1}" src="/photos/${esc(p.file)}"></button>`).join('')}</div>`:'<p>OCR ашиглахын тулд эхлээд барааны зураг нэмнэ үү.</p>'}
    <label>Шошгоны бичвэр<textarea id="labelText" rows="6" maxlength="32000" placeholder="Барааны нэр&#58; …&#10;Брэнд&#58; …&#10;REF …"></textarea></label>
    <div id="labelPreview" aria-live="polite"></div>
    <button class="primary" id="labelApply" type="button" disabled>Хоосон талбарт оруулах</button>`);
  const area=$('#labelText'), preview=$('#labelPreview'), apply=$('#labelApply');
  const field=key=>form.elements.namedItem(key);
  const canFill=key=>field(key)&&!field(key).value.trim()&&(key!=='barcode'||form.querySelectorAll('[data-variant="barCode"]').length<=1);
  function review(){
    const proposals=Object.entries(labelFields(area.value)).filter(([k,v])=>names[k]&&v);
    preview.innerHTML=proposals.map(([key,value])=>`<label class="check">
      <input type="checkbox" data-label-field="${key}" ${canFill(key)?'checked':'disabled'}>
      ${names[key]} · ${esc(value)}</label>`).join('') || (area.value.trim()?'<p>Танигдсан утга алга. Нэр, REF, баркодын өмнөх тэмдэглэгээг шалгана уу.</p>':'');
    apply.disabled=!preview.querySelector(':checked');
  }
  area.oninput=review;
  preview.onchange=()=>{apply.disabled=!preview.querySelector(':checked')};
  let request=0;
  for (const button of modal.querySelectorAll('[data-label-photo]')){
    button.onclick=()=>busy(button,'Уншиж байна…',async()=>{
      const index=++request,before=area.value;
      const result=await api('readLabel',{file:photos[Number(button.dataset.labelPhoto)].file});
      if(!area.isConnected||!modal.open||request!==index||area.value!==before)return;
      if(!result.text.trim())throw Error('Бичвэр олдсонгүй. Илүү тод зураг оруулна уу.');
      if(before.trim()&&!await ask('Оруулсан бичвэрийг солих уу?'))return;
      area.value=result.text.slice(0,32000);
      review();
    });
  }
  apply.onclick=()=>{
    if(!form.isConnected)return;
    const values=labelFields(area.value);
    let count=0;
    for(const check of preview.querySelectorAll(':checked')){
      const key=check.dataset.labelField;
      if(values[key]&&canFill(key)){
        field(key).value=values[key].slice(0,field(key).maxLength>0?field(key).maxLength:160);
        count++;
      }
    }
    if(count)changed();
    modal.close();
    notice(count+' талбар бөглөлөө. Хадгалахаасаа өмнө шошготой тулгаж шалгана уу.');
  };
  area.focus();
}
