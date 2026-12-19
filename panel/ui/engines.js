(()=>{
'use strict';
const en=()=>window.language==='en';
const tr=(a,b)=>en()?b:a;
const entries=[
['Vanilla','classic',3,'V','Чистая игра от Mojang','Official Mojang server'],
['CraftBukkit','plugin',3,'CB','Bukkit API · сборка через Git','Bukkit API · Git build'],
['Spigot','plugin',3,'S','Spigot API · сборка через Git','Spigot API · Git build'],
['Paper','plugin',4,'P','Плагины Paper и Bukkit','Paper and Bukkit plugins'],
['Purpur','plugin',4,'Pu','Гибкие настройки Paper','Customizable Paper fork'],
['Pufferfish','plugin',4,'Pf','Paper · экспериментальные сборки CI','Paper · experimental CI builds'],
['Folia','plugin',6,'F','Параллельная симуляция · особые плагины','Region threads · Folia plugins only'],
['Leaves','plugin',4,'L','Механики Vanilla с плагинами Paper','Vanilla mechanics and Paper plugins'],
['Fabric','mod',4,'Fa','Лёгкий загрузчик модов','Lightweight mod loader'],
['Quilt','mod',4,'Q','Моды Quilt и совместимые Fabric','Quilt and compatible Fabric mods'],
['Forge','mod',6,'Fg','Загрузчик для крупных сборок','Loader for larger modpacks'],
['NeoForge','mod',6,'N','Современные модпаки NeoForge','Current NeoForge packs'],
['Sponge','plugin',4,'Sp','SpongeVanilla · только SpongeAPI','SpongeVanilla · SpongeAPI only'],
['Mohist','hybrid',6,'M','Forge и Bukkit · экспериментально','Forge and Bukkit · experimental'],
['Arclight','hybrid',6,'A','Загрузчик по сборке и плагины Bukkit','Loader per build and Bukkit plugins'],
['Magma','hybrid',6,'Mg','Архивное · нужен свой JAR','Legacy · custom JAR only'],
['Banner','hybrid',5,'Ba','Fabric с модом Banner для Bukkit','Fabric and Banner Bukkit bridge'],
['Velocity','proxy',1,'Ve','Прокси PaperMC · современная пересылка','PaperMC proxy · modern forwarding'],
['BungeeCord','proxy',1,'Bu','Привязка нескольких Java-серверов','Link several Java servers'],
['Waterfall','proxy',1,'W','Поддержка прекращена · свой JAR','Discontinued · custom JAR only'],
['Bedrock','udp',4,'B','Dedicated Server · Windows x64','Dedicated Server · Windows x64'],
['PocketMine-MP','udp',2,'PM','Плагины PHP · без ванильной симуляции','PHP plugins · custom simulation'],
['PowerNukkitX','udp',4,'NX','Java-ядро и плагины для Bedrock','Java runtime and Bedrock plugins']
];
const engine=id=>entries.find(r=>r[0]===id);
const groups={all:['Все','All'],classic:['Базовые','Basic'],plugin:['Плагины','Plugins'],mod:['Моды','Mods'],hybrid:['Гибриды','Hybrids'],proxy:['Прокси','Proxy'],udp:['Bedrock','Bedrock']};
// Local pictograms for the engine picker. No third-party artwork or remote assets.
const marks={
  Vanilla:'M12 2 3 7v10l9 5 9-5V7ZM3 7l9 5 9-5m-9 5v10M8 5l9 4',
  CraftBukkit:'M3 8h18l-3 13H6ZM5 8a7 6 0 0 1 14 0M5 13h4l3-2 3 2h4',
  Spigot:'M2 9h12q7 0 7 6h-5q0-2-3-2H2zM9 9V4M5 4h8m5 14-1 2a2 2 0 1 0 4 0l-2-2',
  Paper:'M2 10 22 3l-5 18-6-6-4 3v-6ZM7 12l15-9-11 12',
  Purpur:'M7 3h10l5 8-10 10L2 11ZM2 11h20M7 3l5 18 5-18',
  Pufferfish:'M7 5l3 2 4-4 1 4 4 1 3 5-3 5-5 1-3 3-2-4-4-3-3 1 2-4-2-4 4 1ZM16 11h1m1 4h3m-12-3h2',
  Folia:'M12 22V10M12 17C4 18 2 13 3 6c5 0 7 1 9 5M12 15C21 14 22 8 21 3c-7 0-9 3-9 8',
  Leaves:'M4 18C1 7 10 4 21 3c0 11-2 20-17 15ZM2 22 16 8m-6 6 6 1',
  Fabric:'M5 4h14l2 4H3ZM4 8v9l-1 3h18l-1-3V8M5 12l14-3M5 16l14-3M7 19l12-3',
  Quilt:'M3 3h18v18H3zM3 12h18M12 3v18M3 12l9-9 9 9-9 9Z',
  Forge:'M2 6h20l-4 5h-3v5l4 2v2H5v-2l4-2v-5H7ZM9 11h6',
  NeoForge:'M3 20V4l11 11V4h7v16h-5L8 12v8z',
  Sponge:'M5 3h14l2 2v14l-2 2H5l-2-2V5ZM8 8h1m5 4h2M8 16h1M17 7h.2M15 17h1',
  Mohist:'M3 18V7l5 4 4-8 4 8 5-4v11ZM7 21h10',
  Arclight:'M13 2 4 14h7l-1 8 10-13h-8ZM2 7l3-3m14 16 3-3',
  Magma:'M5 8q-5 9 4 13c-1-4 1-6 4-8l2 8q11-5 2-15l-1 4-6-8-2 10Z',
  Banner:'M5 22V2m1 2h14l-3 5 3 5H6Zm4 4h3',
  Velocity:'M2 5h9l3 6 4-6h4l-9 15-6-10M2 10h4M3 15h4',
  BungeeCord:'M3 12h4q6 0 6-5a4 4 0 0 0-8 0m16 5h-4q-6 0-6 5a4 4 0 0 0 8 0',
  Waterfall:'M3 4h9q7 0 7 7v7M3 9h8q3 0 3 4v5M3 14h5v4M3 21q3-2 6 0t6 0 6 0',
  Bedrock:'M2 6h20v12H2zM2 12h20M9 6v6m6 0v6',
  'PocketMine-MP':'M7 2h10v20H7ZM10 5h4m-3 14h2m-3-9 2-2 2 2-2 3Z',
  PowerNukkitX:'M3 4h5l13 16h-5ZM16 4h5l-5 6-3-3ZM8 14l3 3-3 3H3Z'
};
const badge=([id,kind])=>`<b aria-hidden="true" class="engineGlyph eg-${kind}"><svg width="23" height="23" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="${marks[id]}"/></svg></b>`;
function draw(value,pick,custom){
  const box=$('#enginePick'); if(!box)return;
  box.innerHTML=`<label class="search">${icon('search',15)}<input type="search" aria-label="${tr('Поиск ядер','Search engines')}" placeholder="${tr('Название или технология','Name or technology')}"></label><div class="eg-filters">${Object.entries(groups).filter(([id])=>!custom||id!=='udp').map(([id,t])=>`<button type="button" class="soft" data-type="${id}" aria-pressed="${id==='all'}">${tr(...t)}</button>`).join('')}</div><div class="eg-grid"></div>`;
  let filter='all';
  const refresh=()=>{
    const query=box.querySelector('input').value.trim().toLowerCase();
    const rows=entries.filter(([id,kind,...rest])=>(!custom||!['Bedrock','PocketMine-MP'].includes(id))&&(filter==='all'||filter===kind)&&[id,...rest].join(' ').toLowerCase().includes(query));
    box.querySelector('.eg-grid').innerHTML=rows.map(row=>`<button type="button" class="eg-choice soft" data-engine="${row[0]}" aria-pressed="${row[0]===value}">${badge(row)}<span><strong>${row[0]}</strong><small>${tr(...groups[row[1]])} · ${row[2]} ${tr('ГБ','GB')}</small></span></button>`).join('')||empty(tr('Нет совпадений','No matches'),'search');
  };
  box.querySelector('input').oninput=refresh;
  box.onclick=e=>{
    const b=e.target.closest('button');
    if(!b)return;
    if(b.dataset.type){filter=b.dataset.type;for(const btn of box.querySelectorAll('[data-type]'))btn.setAttribute('aria-pressed',String(btn===b));refresh()}
    else if(b.dataset.engine){value=b.dataset.engine;pick(value);for(const btn of box.querySelectorAll('[data-engine]'))btn.setAttribute('aria-pressed',String(btn.dataset.engine===value))}
  };
  refresh();
}
// The complete Mojang catalogue is separate from the installable builds of one engine.
// Query descriptors on selection, then check providers one at a time to avoid flooding the bridge.
function historyPicker(host,{cores,template='',stableOnly=false,contact,select,blocked=()=>false}){
  if(!host)return;
  const title=tr('Все версии Minecraft','Minecraft version history');
  const categories=['Release','Snapshot','Pre-release','Release Candidate','Beta','Alpha'];
  const placeholder=tr('Номер версии или дата','Version number or date');
  const label=tr('Категория версии','Version category');
  host.innerHTML=`<details class="vh"><summary>${icon('layers',17)}<strong>${title}</strong><span>Alpha – Release</span>${icon('right',15)}</summary>
    <div class="vh-content">
      <div class="vh-filter">
        <label class="search">${icon('search',15)}<input type="search" autocomplete="off" placeholder="${placeholder}" aria-label="${placeholder}"></label>
        <select aria-label="${label}"><option value="">${tr('Все категории','All categories')}</option>${categories.map(c=>`<option>${c}</option>`).join('')}</select>
        <button class="soft" type="button" data-vh-reload title="${tr('Обновить список Mojang','Reload Mojang catalogue')}" aria-label="${tr('Обновить список Mojang','Reload Mojang catalogue')}">${icon('refresh',16)}</button>
      </div>
      <div class="vh-split"><div class="vh-index"><div class="vh-count" role="status"></div><div class="vh-list"></div></div>
        <div class="vh-info" aria-live="polite"></div></div>
    </div>
  </details>`;
  const get=selector=>host.querySelector(selector);
  const details=get('details'),filter=get('select'),query=get('input'),list=get('.vh-list'),count=get('.vh-count'),info=get('.vh-info');
  const wait=message=>`<div class="vh-loading"><i class="spinner"></i>${esc(message)}</div>`;
  const hint=()=>{info.innerHTML=`<strong>${tr('Совместимость','Compatibility')}</strong>
      <p>${tr('Выберите версию для проверки серверного файла, ядер и Java.','Pick a version to check the server file, engines and Java.')}</p>
      ${stableOnly?`<p>${tr('Для переноса мира доступны только стабильные сборки.','World transfers require a stable build.')}</p>`:''}`};
  const recommended=tr('Рекомендуем','Recommended');
  const format=date=>date.split('-').reverse().join('.');
  let rows=[],selected='',token=0,offline=false;
  const valid=run=>details.isConnected&&details.open&&run===token;
  function paint(){
    if(!rows.length)return;
    const text=query.value.toLowerCase().trim();
    const matches=rows.filter(v=>(!filter.value||v.category===filter.value)&&
      [v.id,v.date,format(v.date),v.category].some(s=>s.toLowerCase().includes(text)));
    count.textContent=(offline?tr('Из кеша · ','Cached · '):'')+tr('Найдено ','Matches ')+matches.length+' / '+rows.length;
    list.innerHTML=matches.map(v=>`<button type="button" class="vh-row" data-vh-id="${esc(v.id)}" aria-pressed="${selected===v.id}">
      <span>${esc(v.id)}${v.recommended?`<small title="${tr('Последний стабильный релиз Mojang','Latest stable Mojang release')}">${recommended}</small>`:''}</span>
      <span>${esc(v.category)}</span><time datetime="${esc(v.date)}">${format(v.date)}</time></button>`).join('')||
      `<p>${tr('Совпадений нет','No matches')}</p>`;
    list.scrollTop=0;
    if(!matches.some(v=>v.id===selected)){++token;selected='';hint()}
  }
  async function load(force=false){
    const run=++token;
    rows=[];selected='';query.disabled=filter.disabled=true;
    count.textContent='';list.innerHTML=wait(tr('Загружаем каталог Mojang…','Loading Mojang catalogue…'));hint();
    try{
      const data=await request('wizardMeta',{history:true,force});
      if(!valid(run))return;
      rows=data.history;offline=data.offline;
      query.disabled=filter.disabled=false;
      paint();
    }catch(error){if(valid(run))list.innerHTML=note(error.message,'warn')}
  }
  async function preview(row,manualContact=''){
    const run=++token;
    selected=row.id;
    for(const button of list.querySelectorAll('[data-vh-id]'))button.setAttribute('aria-pressed',String(button.dataset.vhId===selected));
    info.innerHTML=`<strong>Minecraft ${esc(row.id)}</strong><p>${esc(row.category)} · ${format(row.date)}</p><div class="vh-check"></div>`;
    const target=get('.vh-check');
    target.innerHTML=wait(tr('Проверяем сервер Mojang…','Checking Mojang server…'));
    if(matchMedia('(max-width:680px)').matches)info.scrollIntoView({block:'nearest'});
    try{
      const detail=await request('wizardMeta',{history:true,version:row.id});
      if(!valid(run))return;
      if(!detail.available){
        const issues={
          missing:tr('В манифесте Mojang нет серверного файла для этой версии. Доступен только просмотр.','Mojang lists no server file for this version. Browse only.'),
          unverified:tr('Источник серверного файла не прошёл проверку.','Server download could not be verified.'),
          java:tr('Не удалось определить поддерживаемую Java.','No supported Java runtime identified.'),
          format:tr('Панель не поддерживает установку этой версии.','Installation of this version is unsupported.')
        };
        target.innerHTML=note(issues[detail.reason]||issues.format,'warn');return;
      }
      if(stableOnly&&row.category!=='Release'){
        target.innerHTML=note(tr('Экспериментальная версия. Для неё создайте отдельный сервер, чтобы защитить текущий мир.','Experimental version. Create a separate server to protect the current world.'),'warn');return;
      }
      const paper=manualContact||contact();
      const names=cores.filter(id=>detail.candidates.includes(id));
      const needsContact=names.some(id=>['Paper','Folia'].includes(id));
      const queue=names.filter(id=>paper||!['Paper','Folia'].includes(id));
      target.innerHTML=`<div class="vh-choices"></div><div class="vh-progress"></div>
        ${needsContact?`<details class="vh-contact" ${manualContact?'open':''}><summary>PaperMC · ${tr('указать контакт','provide contact')}</summary>
          <label class="stack">${tr('Публичный адрес для запросов PaperMC','Public contact for PaperMC requests')}<input maxlength="140" placeholder="E-mail / HTTPS URL" value="${esc(paper)}"></label>
          <button type="button" class="soft">${tr('Проверить с PaperMC','Check with PaperMC')}</button></details>`:''}
          <div class="vh-errors"></div>`;
      const choices=get('.vh-choices'),progress=get('.vh-progress'),errors=get('.vh-errors');
      const more=get('.vh-contact button');
      if(more)more.onclick=()=>{const value=get('.vh-contact input').value.trim();if(value)preview(row,value);else get('.vh-contact input').focus()};
      const failed=[];
      let cached=detail.offline;
      for(const core of queue){
        if(!valid(run))return;
        progress.innerHTML=wait(tr('Проверяем ','Checking ')+core+'…');
        try{
          const checked=await request('wizardBuilds',{probe:true,core,version:row.id,template,stableOnly,contact:['Paper','Folia'].includes(core)?paper:''});
          if(!valid(run))return;
          if(!checked.supported)continue;
          cached ||= checked.offline;
          const item=document.createElement('button');
          item.type='button';item.className='soft';item.dataset.vhCore=core;
          item.innerHTML=`<span>${esc(core)}${checked.beta?' · '+tr('Тест','Preview'):''}</span><small>Java ${checked.major}</small>${icon('right',14)}`;
          item.onclick=()=>{
            if(!valid(run)||blocked())return;
            details.open=false;
            select(core,row.id,checked.beta,paper);
          };
          choices.append(item);
        }catch(e){if(!valid(run))return;failed.push(core+' · '+e.message)}
      }
      if(!valid(run))return;
      progress.textContent=(cached?tr('Из кеша · ','Cached · '):'')+(choices.childElementCount?
        tr('Выберите ядро для этой версии.','Select an engine for this version.'):
        tr('Совместимых сборок не найдено.','No compatible builds found.'));
      if(failed.length)errors.innerHTML=`<details><summary>${tr('Не удалось проверить','Could not check')} · ${failed.length}</summary>${failed.map(text=>`<p>${esc(text)}</p>`).join('')}</details>`;
    }catch(error){if(valid(run))target.innerHTML=note(error.message,'warn')}
  }
  details.ontoggle=()=>{
    if(!details.open){++token;selected='';return}
    if(rows.length)paint();else load();
  };
  filter.onchange=query.oninput=paint;
  host.addEventListener('keydown',e=>{
    if(e.key==='Enter'&&e.target.matches('input')){
      e.preventDefault();
      if(e.target!==query)get('.vh-contact button')?.click();
    }
  });
  get('[data-vh-reload]').onclick=()=>load(true);
  list.onclick=e=>{
    const button=e.target.closest('[data-vh-id]');if(!button||blocked())return;
    const row=rows.find(v=>v.id===button.dataset.vhId);if(row)preview(row);
  };
}
window.EngineUI={draw,engine,historyPicker,summary:id=>{
  const row=engine(id);if(!row)return '';
  return `<div class="eg-summary">${badge(row)}<div><strong>${row[0]}</strong><p>${tr(row[4],row[5])} · ${row[2]} ${tr('ГБ рекомендуется','GB recommended')}</p></div></div>`;
}};
window.openEngine=()=>{
  const sid=activeId;
  const needs=['Velocity','Folia','Paper'].includes(st.core);
  const title=tr('Обновить ядро','Update engine');
  const details=window.EngineUI.summary(st.core);
  modal(title,details+`<p>${tr('Обновление в рамках текущей версии игры. Старая сборка сохранится в backups. Сервер должен быть остановлен.','Same game version only. The previous build is preserved in backups. Stop the server first.')}</p>`+(needs?'<label class="stack">PaperMC · Email / URL<input id="egContact"></label>':''),
    btn('agree',tr('Проверить сборки','Check builds'),'refresh','primary','off'),async()=>{
      const contact=$('#egContact')?.value?.trim()||'';
      const target=$('#dialog [data-act=agree]');target.disabled=true;
      try{
        const check=await request('engineCheck',{contact});
        if(activeId!==sid||!target.isConnected||!$('#dialog').open)return;
        const variants=Object.fromEntries(check.builds.map(x=>[x.build,x.build+(x.beta?' · Beta':'')]));
        modal(title,details+`<p>${tr('Установлено','Installed')} · ${esc(check.current)}</p><label class="stack">${tr('Сборка','Build')}<select id="targetBuild">${options(variants,check.builds[0].build)}</select></label>`,
          btn('agree',tr('Продолжить','Continue'),'arrow','primary','off'),()=>{
            const build=$('#targetBuild').value;
            ask(title,tr('Заменить сборку на ','Replace build with ')+build+'?',title,()=>run(title+'…','engineUpdate',{contact,build,confirm:check.sha}),true);
          });
      }catch(e){summary(title,e.message)}finally{target.disabled=false}
    });
};
})();
