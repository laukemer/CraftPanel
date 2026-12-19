(()=>{
'use strict';
let last={source:'modrinth',query:'',sort:'popular',loader:'',version:''};
let releaseView=0,serverOnly=true;
const cores={fabric:'Fabric',quilt:'Quilt',forge:'Forge',neoforge:'NeoForge'};
const react=(el,fn)=>{el.onclick=async e=>{try{await fn(e)}catch(err){summary('Модпаки',err.message)}}};
const loading=message=>`<div class="row"><i class="spinner"></i>${esc(message)}</div>`;
const allowedImage=u=>/^https:\/\/(cdn\.modrinth\.com|media(filez)?\.forgecdn\.net)\//i.test(u||'');
const piece=(r,i)=>{
  const meta=[...new Set([...(r.loaders||[]),...(r.categories||[])])].slice(0,4).join(' · ');
  const badge=allowedImage(r.icon)?`<img loading="lazy" referrerpolicy="no-referrer" alt="" src="${esc(r.icon)}">`:'';
  return `<button type="button" class="pk-tile" data-pack="${i}">
    <div class="pk-title">${badge}<div class="pk-mark" ${badge?'hidden':''}>${icon('box',25)}</div>
      <div class="grow"><strong>${esc(r.title)}</strong><small>${esc(r.author)} · ${num(r.downloads)} загрузок</small></div></div>
    <p class="pk-desc">${esc(r.desc)}</p>
    <div class="pk-meta"><span title="${esc(meta)}">${esc(meta)}</span>${r.server==='unsupported'?'Нет серверной сборки':'Версии'}${icon('right',15)}</div></button>`;
};
const packArgs=pack=>({pack,...(pack.path?{packPath:pack.path}:{})});
async function inspect(pack,installed){
  const ver=++releaseView,sid=activeId;
  modal('Проверка сборки',loading('Проверяем архив, версию игры и загрузчик…'));
  const current=()=>ver===releaseView&&sid===activeId&&$('#dialog[open] .spinner');
  let r;
  try{r=await request('packInspect',packArgs(pack))}catch(e){if(current())summary('Не удалось проверить сборку',e.message);return}
  if(!current())return;
  const hints=`<p>${esc([r.label,r.format,r.mods?r.mods+' модов по описанию':'',r.bytes?size(r.bytes):''].filter(Boolean).join(' · '))}</p>
    ${r.core?`<strong>Minecraft ${esc(r.version)} · ${esc(r.core)} ${esc(r.pickedBuild)}</strong>`:''}
    <p>Ориентир по памяти — ${num(r.heap)} ГБ. Итоговый расход зависит от мира и числа игроков. Проверьте требования автора.</p>
    ${r.warning?note(r.warning,'warn'):''}${note('Моды выполняют код на вашем ПК. Выбирайте доверенные источники. Несовместимые файлы могут остановить установку.') }`;
  if(installed){
    modal('Обновить модпак?',hints+'<p>Будет создана резервная копия. Потребуется та же версия игры и совместимая сборка загрузчика. Сторонние изменения в mods блокируют замену.</p>',
      btn('agree','Создать копию и обновить','download','primary','off'),async()=>{
        $('#dialog').close();
        if(sid===activeId&&await run('Обновление модпака…','packUpdate',{...packArgs(r.pack),confirm:'UPDATE'},true))await refresh();
      });
    return;
  }
  let manual='';
  if(!r.version||!r.core){
    const meta=await request('wizardMeta');if(!current())return;
    if(!r.core)manual+='<label class="stack">Загрузчик<select id="pkCore">'+options({Fabric:'Fabric',Quilt:'Quilt'},'Fabric')+'</select></label>';
    if(!r.version)manual+='<label class="stack">Minecraft<select id="pkGame">'+options(Object.fromEntries(meta.versions.map(v=>[v,v])))+'</select></label>';
  }
  modal(r.name||'Установка модпака',hints+manual,btn('agree','Настроить сервер','arrow','primary'),async()=>{
    const setup={name:(r.name||'Modpack').replace(/[\x00-\x1f<>:"/\\|?*]/g,' ').slice(0,60).trim()||'Modpack',pack:r.pack,heap:r.heap||6,
      version:r.version||$('#pkGame').value,core:r.core||$('#pkCore').value,pickedBuild:r.pickedBuild||''};
    $('#dialog').close();await chooseWay('install',setup);
  });
}
async function fromDisk(installed){
  const path=await request('pickPack');
  if(path)await inspect({source:'local',path},installed);
}
async function versions(item,filters,installed,offset=0){
  if(item.server==='unsupported')return summary(item.title,'Автор не указал поддержку сервера или запретил стороннюю загрузку. Проверьте серверный архив у автора сборки.');
  const id=++releaseView,sid=activeId,project=item.id||item.project;
  modal(item.title,loading('Запрашиваем выпуски…'));
  const valid=()=>id===releaseView&&sid===activeId&&$('#dialog[open] .spinner');
  let result;
  try{result=await request('packVersions',{source:item.source,project,version:filters.version,loader:filters.loader,offset})}
  catch(e){if(valid())summary(item.title,e.message);return}
  if(!valid())return;
  const rows=result.items.map((v,i)=>{
    const state=v.server==='unsupported'?'Нет серверного выпуска':installed?.versionId===v.versionId?'Установлено':'';
    const details=[v.game,v.loader,v.bytes?size(v.bytes):'',String(v.date||'').slice(0,10),state].filter(Boolean).join(' · ');
    return `<button type="button" data-rel="${i}" ${state?'disabled':''}><span>${esc(v.label)}<small>${esc(details)}</small></span>${state?'':icon('right',17)}</button>`;
  });
  modal(item.title,`<p>${esc(item.desc||'Выберите другую версию установленной сборки.')}</p>
    ${result.items.some(x=>x.server==='unknown')?note('Совместимость не заявлена автором. Состав проверяется при установке.','warn'):''}
    <div class="pk-versions">${rows.join('')||empty('Для выбранных условий нет серверного выпуска.','box')}
    ${offset?'<button data-rel="first">К первым выпускам</button>':''}${result.next>=0?'<button data-rel="more">Ещё выпуски</button>':''}</div>`);
  react($('.pk-versions'),async e=>{
    const button=e.target.closest('[data-rel]');if(!button||button.disabled)return;
    const i=button.dataset.rel;
    if(['first','more'].includes(i))return versions(item,filters,installed,i==='first'?0:result.next);
    return inspect({source:item.source,project,versionId:result.items[Number(i)].versionId},installed);
  });
}
window.renderPacks=async box=>{
  let serial=0;
  const filter=(key,label,values)=>`<label class="stack">${label}<select name="${key}">${options(values,last[key])}</select></label>`;
  box.innerHTML=`<div class="row wrap"><label class="row grow"><input type="checkbox" id="pkServer" ${serverOnly?'checked':''}>Поддержка сервера указана автором</label><button class="soft" id="pkFile">${icon('upload',16)}Импорт ZIP / MRPACK</button></div>
    <form class="pk-filters">
      <label class="stack">Название<input name="query" type="search" maxlength="90" value="${esc(last.query)}" placeholder="Например, Cobblemon"></label>
      ${filter('source','Источник',{modrinth:'Modrinth',curse:'CurseForge'})}
      <label class="stack">Minecraft<input name="version" maxlength="12" value="${esc(last.version)}" placeholder="Любая версия" pattern="[0-9]+\\.[0-9]+(\\.[0-9]+)?"></label>
      ${filter('loader','Загрузчик',{'':'Любой',...cores})}
      ${filter('sort','Сортировка',{popular:'Популярные',downloads:'Загрузки',updated:'Обновление'})}
      <button class="primary" type="submit">${icon('search',16)}Найти</button>
    </form><div class="pk-shelf" aria-live="polite"></div>`;
  const root=box.querySelector('.pk-shelf'),form=box.querySelector('form');
  react($('#pkFile'),()=>fromDisk());
  const meta=request('packMeta').catch(()=>null);
  const search=async(offset=0)=>{
    if(!form.reportValidity())return;
    const token=++serial,params=last=Object.fromEntries(new FormData(form));
    $('#pkServer').parentElement.hidden=params.source!=='modrinth';
    root.innerHTML=loading('Ищем в каталоге…');
    try{
      if(params.source==='curse'&&!(await meta)?.curse)throw Error('Для CurseForge задайте CURSEFORGE_API_KEY в переменных среды вашего пользователя Windows и перезапустите панель. Не отправляйте ключ другим людям.');
      const r=await request('packSearch',{...params,offset,serverOnly});
      if(!root.isConnected||token!==serial)return;
      const prev=offset?'<button data-skip="'+Math.max(0,offset-18)+'">Назад</button>':'';
      const next=r.next>=0?'<button data-skip="'+Number(r.next)+'">Дальше</button>':'';
      root.innerHTML=`<div class="row wrap"><span class="pk-caption grow">${params.source==='curse'?'CurseForge':'Modrinth'} · ${num(r.total)} сборок</span>${prev}${next}</div>
        ${r.items.length?'<div class="pk-grid">'+r.items.map(piece).join('')+'</div>':empty('Попробуйте другую версию игры или загрузчик.','search')}`;
      root.querySelectorAll('img').forEach(img=>{const fallback=()=>{img.hidden=true;img.nextElementSibling.hidden=false};img.onerror=fallback;if(img.complete&&!img.naturalWidth)fallback()});
      react(root,async e=>{
        const b=e.target.closest('button');if(!b)return;
        if(b.dataset.skip!==undefined){$('#content').scrollTo(0,0);return search(Number(b.dataset.skip))}
        if(b.dataset.pack!==undefined)return versions(r.items[Number(b.dataset.pack)],params);
      });
    }catch(e){if(root.isConnected&&token===serial)root.innerHTML=note(e.message,'warn')}
  };
  $('#pkServer').onchange=e=>{serverOnly=e.target.checked;search()};
  form.onsubmit=e=>{e.preventDefault();search()};
  form.onchange=e=>{if(e.target.tagName==='SELECT')search()};
  await search();
};
window.packPanel=async box=>{
  if(st.legacy||!Object.values(cores).includes(st.core))return;
  const anchor=document.createElement('section');box.prepend(anchor);
  try{
    const {installed:i}=await request('packMeta');
    if(!i||!anchor.isConnected)return;
    anchor.innerHTML=card('Установленная сборка',`<div class="item"><div class="grow"><strong>${esc(i.title)}</strong><small>${esc([i.label,i.core,i.version].filter(Boolean).join(' · '))}</small></div>${btn('','Обновить','refresh','soft','off','data-upgrade-pack')}</div>`);
    react(anchor,async e=>{if(!e.target.closest('[data-upgrade-pack]'))return;
      if(i.source==='local')return fromDisk(i);
      return versions(i,{version:i.version,loader:i.core.toLowerCase()},i);
    });rules();
  }catch(e){if(anchor.isConnected)anchor.innerHTML=note(e.message,'warn')}
};
})();
