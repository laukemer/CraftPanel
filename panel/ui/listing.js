'use strict';
paths.listing='M3 4h18v16H3z M6 16l4-5 3 3 2-2 3 4 M16 8h1';
const listingDrafts=new WeakMap();

function previewMotd(target,value){
  const colors=['000000','0000aa','00aa00','00aaaa','aa0000','aa00aa','ffaa00','aaaaaa',
    '555555','5555ff','55ff55','55ffff','ff5555','ff55ff','ffff55','ffffff'];
  let style={};
  target.replaceChildren();
  for(const part of value.split(/(§[0-9a-fk-or])/i)){
    if(/^§[0-9a-fk-or]$/i.test(part)){
      const code=part[1].toLowerCase();
      if(code==='r')style={};
      else if(/[0-9a-f]/.test(code))style={color:'#'+colors[parseInt(code,16)]};
      else if(code==='l')style.fontWeight='bold';
      else if(code==='o')style.fontStyle='italic';
      else if(code==='m'||code==='n')style.textDecoration=code==='m'?'line-through':'underline';
    }else if(part){
      const span=document.createElement('span');
      Object.assign(span.style,style);
      span.textContent=part;
      target.append(span);
    }
  }
}

// Check the coded size before asking WebView2 for a decoded bitmap.
function listingPixels(view,type){
  if(view.byteLength<30)return 0;
  if(type==='image/png'&&view.getUint32(0)===0x89504e47&&view.getUint32(12)===0x49484452)
    return view.getUint32(16)*view.getUint32(20);
  if(type==='image/webp'&&view.getUint32(0)===0x52494646&&view.getUint32(8)===0x57454250){
    switch(view.getUint32(12)){
      case 0x56503858: // VP8X
        return (1+(view.getUint32(24,true)&0xffffff))*(1+(view.getUint32(26,true)>>>8));
      case 0x5650384c: // VP8L
        return (1+(view.getUint16(21,true)&0x3fff))*(1+((view.getUint32(21,true)>>>14)&0x3fff));
      case 0x56503820: // VP8
        return (view.getUint16(26,true)&0x3fff)*(view.getUint16(28,true)&0x3fff);
    }
  }
  if(type==='image/jpeg'&&view.getUint16(0)===0xffd8){
    let pos=2;
    while(pos+9<=view.byteLength&&view.getUint8(pos++)===0xff){
      while(pos+8<=view.byteLength&&view.getUint8(pos)===0xff)pos++;
      if(pos+8>view.byteLength)return 0;
      const marker=view.getUint8(pos++),length=view.getUint16(pos);
      if(length<2||pos+length>view.byteLength||marker===0xda)return 0;
      if([0xc0,0xc1,0xc2].includes(marker))return view.getUint16(pos+3)*view.getUint16(pos+5);
      pos+=length;
    }
  }
  return 0;
}

async function makeListingIcon(file){
  const t=serverText;
  if(!['image/png','image/jpeg','image/webp'].includes(file.type)||file.size>10*1024*1024)
    throw Error(t('Выберите PNG, JPG или WebP до 10 МБ.','Choose a PNG, JPG or WebP up to 10 MB.'));
  const header=file.type==='image/jpeg'?file:file.slice(0,32);
  const pixels=listingPixels(new DataView(await header.arrayBuffer()),file.type);
  if(!pixels)throw Error(t('Не удалось прочитать размеры изображения.','Cannot read the image dimensions.'));
  if(pixels>40000000)throw Error(t('Выберите изображение до 40 Мп.','Choose an image up to 40 MP.'));
  const bitmap=await createImageBitmap(file).catch(()=>null);
  if(!bitmap)throw Error(t('Не удалось открыть изображение.','Unable to open image.'));
  try{
    const {width:w,height:h}=bitmap,side=Math.min(w,h);
    if(!side||w*h>40000000)throw Error(t('Выберите изображение до 40 Мп.','Choose an image up to 40 MP.'));
    const canvas=document.createElement('canvas');
    canvas.width=canvas.height=64;
    const ctx=canvas.getContext('2d');
    ctx.imageSmoothingQuality='high';
    ctx.drawImage(bitmap,(w-side)/2,(h-side)/2,side,side,0,0,64,64);
    return canvas.toDataURL('image/png');
  }finally{bitmap.close()}
}

async function renderListing(header){
  const t=serverText;
  $('#page').innerHTML=header+'<div id="listingBody" aria-busy="true"><i class="spinner"></i></div>';
  const host=$('#listingBody');
  let info;
  try{info=await request('listingInfo')}
  catch(e){
    host.removeAttribute('aria-busy');
    host.innerHTML=note(e.message,'warn')+btn('discard',t('Повторить','Retry'),'refresh');
    return;
  }
  if(!host.isConnected)return;
  host.removeAttribute('aria-busy');
  const help=info.canIcon&&!info.enabled?note(t('Ответы на запросы списка отключены в server.properties (enable-status=false).','Server list replies are disabled in server.properties (enable-status=false).'),'warn'):'';
  const picture=info.canIcon?`<div class="listing-upload">
    <strong>${t('Значок сервера','Server icon')}</strong>
    <div class="row wrap">
      <input id="listingFile" hidden type="file" accept="image/png,image/jpeg,image/webp">
      <button id="listingChoose" type="button">${icon('upload',16)}${t('Выбрать файл','Choose image')}</button>
      <button id="listingReset" class="soft" type="button">${icon('trash',16)}${t('Убрать','Remove')}</button>
    </div>
    <small id="listingHint" role="status"></small>
  </div>`:note(t('Значки доступны с Minecraft Java 1.7.','Icons require Minecraft Java 1.7 or later.'));
  const body=`<form id="editor" class="listing"><div class="body">
    ${help}
    <div class="listing-grid">
      <div class="listing-fields">
        <label class="stack" for="listingMotd">
          <strong>${t('Название и описание для всех','Public name and description')}</strong>
          <textarea id="listingMotd" class="listing-motd" name="motd" rows="2" maxlength="256" autocomplete="off" spellcheck="false" aria-describedby="listingCount"></textarea>
          <small id="listingCount"></small>
        </label>
        <input type="hidden" name="iconChange" value="">
        ${picture}
      </div>
      <div class="listing-sample">
        <strong>${t('Предпросмотр','Preview')}</strong>
        <div class="listing-preview">
          <div id="listingPicture"></div>
          <div class="listing-copy">
            <div class="listing-line">${t('Название у игрока','Player’s saved name')}</div>
            <div id="listingPreview"></div>
          </div>
        </div>
        <small>${t('Верхнюю строку каждый игрок задаёт в своей игре. Сервер передаёт значок и две строки под названием.','Each player sets the top line in their game. The server sends the icon and the two lines below.')}</small>
      </div>
    </div>
    ${st.running?note(t('Чтобы сохранить оформление, остановите сервер.','Stop the server to save changes.'),'warn'):''}
  </div>
  <div class="actions">
    <small>${t('Игроки увидят изменения после запуска сервера.','Changes appear when the server starts.')}</small>
    ${btn('discard',t('Отменить изменения','Discard'))}
    <button type="submit" class="primary" data-rule="off">${icon('save',16)}${t('Сохранить','Save')}</button>
  </div></form>`;
  host.innerHTML=card('Minecraft Java Edition',body,'','listing-card')+
    `<section class="listing-local card"><div><h2>${t('Название на этом ПК','Name on this PC')}</h2>
      <small>${t('Измените верхнюю строку в своём списке серверов Minecraft.','Edit the top line in your own Minecraft server list.')}</small></div>
      <button id="listingLocal" type="button" data-rule="free">${icon('edit',16)}${t('Изменить название','Rename')}</button></section>`;
  const form=$('#editor'),input=$('#listingMotd'),preview=$('#listingPreview');
  before={motd:info.motd,iconChange:''};
  const draft={proof:info.proof,loading:false};
  listingDrafts.set(form,draft);
  input.value=info.motd;
  input.oninput=()=>{
    const tooMany=input.value.split('\n').length>2;
    const error=t('Оставьте не больше двух строк.','Use at most two lines.');
    input.setCustomValidity(tooMany?error:'');
    $('#listingCount').textContent=tooMany?error:`MOTD · ${t('До двух строк','Up to two lines')} · ${input.value.length}/256`;
    $('#listingCount').classList.toggle('listing-error',tooMany);
    previewMotd(preview,input.value);
  };
  input.oninput();
  if(info.canIcon)setupListingImage(form,draft,info);
  else $('#listingPicture').hidden=true;
  $('#listingLocal').onclick=openLocalTitle;
  rules();
}

function setupListingImage(form,draft,info){
  const t=serverText,file=$('#listingFile'),choose=$('#listingChoose'),reset=$('#listingReset');
  const box=$('#listingPicture'),hint=$('#listingHint');
  function show(){
    const src=draft.icon??info.icon;
    const removed=draft.icon==='';
    box.innerHTML=src?`<img alt="${t('Значок сервера','Server icon')}" src="${esc(src)}" width="64" height="64">`:icon('terrain',34);
    form.elements.iconChange.value=removed?'remove':draft.icon?'new':'';
    reset.disabled=!src&&(removed||!info.hasIcon);
    hint.classList.toggle('listing-error',info.invalid&&draft.icon==null);
    hint.textContent=removed?t('При сохранении старый значок переместится в backups.','Saving moves the old icon to backups.'):
      info.invalid&&!src?t('Файл server-icon.png повреждён или имеет неверный размер.','Invalid or incorrectly sized server-icon.png.'):
      t('PNG, JPG или WebP до 10 МБ. Панель обрежет картинку по центру и уменьшит до 64 × 64.','PNG, JPG or WebP up to 10 MB. Center cropped to 64 × 64.');
  }
  choose.onclick=()=>file.click();
  reset.onclick=()=>{draft.icon=info.hasIcon?'':undefined;show()};
  file.onchange=async()=>{
    const item=file.files[0];file.value='';
    if(!item||draft.loading)return;
    draft.loading=choose.disabled=reset.disabled=true;
    try{draft.icon=await makeListingIcon(item)}
    catch(e){if(form.isConnected)toast(e.message,true)}
    finally{draft.loading=choose.disabled=false;show()}
  };
  show();
}

async function saveListing(after){
  const form=$('#editor'),draft=listingDrafts.get(form),t=serverText;
  if(!draft||task)return;
  if(draft.loading)return toast(t('Дождитесь загрузки изображения.','Wait for the image to load.'));
  if(!isDirty())return toast(t('Изменений нет.','No changes.'));
  const payload={motd:form.elements.motd.value,proof:draft.proof,icon:draft.icon,confirm:'LISTING'};
  const controls=[...form.querySelectorAll('button,textarea')].filter(el=>!el.disabled);
  for(const el of controls)el.disabled=true;
  const ok=await run(t('Сохранение оформления…','Saving listing…'),'listingSave',payload);
  if(!form.isConnected)return;
  if(ok){if(after)after();else renderEditor()}
  else{for(const el of controls)el.disabled=false;rules()}
}

function openLocalTitle(){
  const t=serverText;
  let result,sequence=0;
  modal(t('Название на этом ПК','Name on this PC'),
    `<p>${t('Закройте Minecraft и выберите сохранённый сервер по адресу. Перед изменением панель сделает копию servers.dat рядом с оригиналом.','Close Minecraft and choose the saved server by address. A backup of servers.dat will be saved next to it.')}</p>
    <label class="stack">${t('Папка игры','Game folder')}
      <select id="localProfile"><option value="legacy">TLauncher Legacy</option><option value="default">Minecraft Java (.minecraft)</option></select></label>
    <label class="stack">${t('Запись в списке','Saved server')}<select id="localEntry" disabled></select></label>
    <label class="stack">${t('Новое название','New name')}<input id="localName" maxlength="64" required disabled autocomplete="off"></label>
    <div id="localHint" role="status"></div>`,
    btn('agree',t('Переименовать','Rename'),'save','primary','','disabled'),async()=>{
      if(save.disabled||!name.reportValidity()||!result||!entry.value||task)return;
      const body={profile:profile.value,index:Number(entry.value),name:name.value.trim(),proof:result.proof,confirm:'LOCAL_TITLE'};
      $('#dialog').close();
      await run(t('Изменение названия…','Renaming…'),'localTitleSave',body);
    });
  const profile=$('#localProfile'),entry=$('#localEntry'),name=$('#localName');
  const save=$('#dialog [data-act="agree"]'),hint=$('#localHint');
  name.oninput=()=>{save.disabled=!name.value.trim()||name.value.trim()===name.defaultValue};
  entry.onchange=()=>{
    const item=result?.entries.find(row=>String(row.index)===entry.value);
    name.defaultValue=name.value=item?.name||'';
    name.disabled=!item;
    save.disabled=true;
  };
  profile.onchange=async()=>{
    const stamp=++sequence;
    result=null;
    entry.replaceChildren(new Option(t('Выберите сервер','Choose a server'),''));
    entry.disabled=true;entry.onchange();
    hint.textContent=t('Читаю список серверов…','Loading servers…');
    try{
      const data=await request('localTitleInfo',{profile:profile.value});
      if(!profile.isConnected||stamp!==sequence)return;
      result=data;
      for(const row of data.entries)entry.add(new Option(row.name+' · '+row.address,String(row.index)));
      entry.disabled=!data.entries.length;
      hint.textContent=entry.disabled?t('Сначала добавьте сервер в Minecraft.','Add the server in Minecraft first.'):'';
    }catch(e){if(stamp===sequence)hint.textContent=e.message}
  };
  profile.onchange();
}
