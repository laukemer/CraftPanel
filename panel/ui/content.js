'use strict';
(()=>{
const EN=window.CONTENT_EN={
 'Каталог':'Discover','Библиотека':'Library','Последнее изменение':'Latest change','Откатить':'Undo','Отменить последнее изменение?':'Undo the last change?',
 'Восстановятся только файлы, затронутые последней операцией каталога.':'Only files modified by the last catalog operation will be restored.',
 'Поиск по названию':'Search by name','Поиск в библиотеке':'Search installed files','Найти':'Search','Категория':'Category','Источник':'Source','Порядок сортировки':'Sort order',
 'По скачиваниям':'Downloads','Недавно обновлены':'Recently updated','По совпадению':'Relevance','Подходит серверу':'Compatible only','Все категории':'All categories',
 'Оптимизация':'Optimization','Библиотеки':'Libraries','Управление':'Management','Магия':'Magic','Технологии':'Technology','Приключения':'Adventure','Генерация мира':'World generation','Утилиты':'Utilities',
 'Назад':'Previous','Далее':'Next','Страница':'Page','Моды':'Mods','Плагины':'Plugins','Сборки':'Modpacks','Скачать':'Download','Тип проекта':'Content type',
 'Подбираем проекты…':'Looking for projects…','Проверяем совместимость…':'Checking compatibility…','Чтение библиотеки…':'Reading library…',
 'Ничего не найдено':'No matches','Попробуйте изменить источник или фильтры.':'Try another source or filter.',
 'Нужен сервер с поддержкой модов или плагинов.':'Use a server with a mod or plugin loader.',
 'Числовой ID ресурса':'Numeric resource ID','Например, ViaVersion/ViaVersion':'Example, ViaVersion/ViaVersion',
 'Укажите репозиторий в формате owner/repository.':'Enter a repository in owner/repository format.',
 'Введите ID ресурса с сайта SpigotMC.':'Enter the resource ID from SpigotMC.',
 'Сайт проекта':'Project site','Совместимые версии':'Compatible versions','Версия':'Version','Ядро':'Loader','Проверка':'Verification','Лицензия':'License',
 'Установить':'Install','Установлено':'Installed','Зависимости':'Dependencies','Обязательные':'Required','Конфликты':'Conflicts',
 'Не заявлены':'Not declared','Показать ещё':'Show more','Скачать и установить':'Download & install','Встроенный каталог':'Content browser',
 'Не указан':'Not specified','Нет стабильных выпусков под это ядро и версию.':'No stable releases for this loader and version.',
 'В каталоге доступны релизы GitHub с контрольной суммой по ссылке автора. Другие загрузки доступны на странице проекта.':'Only author-linked GitHub releases with checksums can be installed here. Other downloads are available on the project page.',
 'У GitHub нет сведений о версии игры. Сверьте совместимость и зависимости на странице автора. При установке проверяются SHA-256 и тип JAR.':'GitHub does not specify the game version. Check compatibility and dependencies on the author’s page. Installation verifies SHA-256 and JAR type.',
 'Сборки устанавливаются в пустую папку mods. Будут загружены серверные моды с Modrinth и новые текстовые конфиги. Скрипты, дополнительные загрузки и клиентские файлы пропускаются. Сверьте версию загрузчика.':'Packs require an empty mods folder. Server mods from Modrinth and new text configs are installed. Scripts, optional downloads and client files are skipped. Check your loader version.',
 'Серверные дополнения выполняют код при запуске. Выбирайте доверенных авторов.':'Server extensions run code at startup. Choose trusted authors.',
 'Перед изменениями остановите сервер.':'Stop the server before making changes.',
 'Изменение папки mods нарушит проверку фиксированного набора UPDATE.bat. Обновляйте изменённый набор здесь.':'Changing mods will prevent UPDATE.bat from validating the original set. Use this library for future updates.',
 'Для CurseForge задайте переменную CURSEFORGE_API_KEY с ключом, полученным для приложения, и перезапустите CraftPanel.':'Set CURSEFORGE_API_KEY to the key issued for this app and restart CraftPanel.',
 'Устанавливаем файлы и зависимости…':'Installing files and dependencies…','Подготовка отката…':'Restoring files…','Сохраняем изменения…':'Saving changes…','Обновляем файлы…':'Updating files…',
 'Обновить':'Update','Отключить':'Disable','Включить':'Enable','Удалить':'Remove','Доступно обновление':'Update available','Последняя версия уже установлена.':'Already up to date.',
 'Удалить дополнение?':'Remove this extension?','Файл будет помещён в резервную копию.':'This file will be backed up.',
 'Локальный файл':'Local file','Отключено':'Disabled','Активно':'Enabled','В библиотеке пока пусто':'Your library is empty','Добавьте проект из каталога.':'Add a project from Discover.',
 'Ошибка загрузки':'Could not load content','Повторить':'Retry','Снимки экрана':'Screenshots','Нет данных':'Unknown','Автор':'Author','Скачивания':'Downloads',
 'Связанные проекты устанавливаются автоматически при наличии обязательных зависимостей в API.':'Required dependencies declared by the provider are installed automatically.',
 'Файл':'File','Версия для установки':'Version to install','Без изменений':'Unchanged','Результат':'Result','Ключ API':'API key','Последняя операция отменена.':'Last change reverted.','Изменения сохранены. Доступен откат.':'Changes saved. Undo is available.','Эта версия уже установлена.':'This version is already installed.','Установлена последняя версия.':'Already up to date.','Загрузка отменена':'Download canceled',
 'Выпуски на GitHub':'GitHub releases','Скачивания за 20 выпусков':'Downloads over 20 releases',
 'Для обновления с GitHub проверьте релизы вручную.':'Review GitHub releases manually to update.',
 'Получить ключ':'Get an API key','Папка модов':'Mods folder','Папка плагинов':'Plugins folder','Поддерживаемые ядра':'Supported loaders','Файл не найден на Modrinth. Проверьте обновления у автора.':'This file is not listed on Modrinth. Check with the author for updates.','Компонент уже установлен. Для обновлений откройте библиотеку.':'This project is already installed. Use the library to check for updates.','Проверьте совместимость со своей версией Minecraft.':'Verify compatibility with your Minecraft version.','Страница сборки':'Pack page','Только стабильные версии':'Stable releases only'
};
const T=k=>(window.language==='en'||document.documentElement.lang==='en')?(EN[k]||window.tr?.(k)||k):k;
function message(s){
  if(window.language!=='en'&&document.documentElement.lang!=='en')return s;
  return T(s).replace(/^Установлено файлов — (\d+)\. Пропущено — (\d+)\./,'Installed $1 files. Skipped $2.').replace('Проверьте версию загрузчика и настройки сборки перед запуском.','Check the loader version and modpack settings before launching.');
}
const fileSize=n=>window.language==='en'||document.documentElement.lang==='en'?new Intl.NumberFormat('en',{maximumFractionDigits:1}).format(n/(n>=1048576?1048576:1024))+(n>=1048576?' MB':' KB'):size(n);
const sources={modrinth:'Modrinth',hangar:'Hangar',curse:'CurseForge',spigot:'SpigotMC',github:'GitHub Releases'};
const collections={'':'Все категории',optimization:'Оптимизация',library:'Библиотеки',management:'Управление',utility:'Утилиты',worldgen:'Генерация мира',magic:'Магия',technology:'Технологии',adventure:'Приключения'};
const thumb=src=>{
  try {
    const u=new URL(src);
    const hosts=['cdn.modrinth.com','hangarcdn.papermc.io','avatars.githubusercontent.com','www.spigotmc.org','media.forgecdn.net','mediafilez.forgecdn.net'];
    if(u.protocol==='https:' && hosts.includes(u.hostname) && !u.username && !u.password && !u.port)return esc(u.href);
  }catch{}
  return '';
};
const picture=(p,large=false)=>{
  const url=thumb(p.icon);
  return `<span class="ct-icon${large?' ct-wide':''}">${icon(p.kind==='modpack'?'layers':'box',large?29:22)}${url?`<img width="46" height="46" src="${url}" alt="" loading="lazy" referrerpolicy="no-referrer">`:''}</span>`;
};
const choices=(o,v)=>options(Object.fromEntries(Object.entries(o).map(([k,s])=>[k,T(s)])),v);
const button=(act,txt,ic='',cls='',idx='',needsOff=false)=>`<button type="button" class="${cls}" data-cmd="${act}" data-n="${idx}" ${needsOff?'data-rule="off"':''}>${ic?icon(ic,16):''}${esc(T(txt))}</button>`;
const spinner=txt=>`<div class="ct-loading" role="status"><i class="spinner"></i>${esc(T(txt))}</div>`;
const emptyBlock=(title,desc,more='')=>`<div class="card ct-empty">${icon('box',36)}<strong>${esc(T(title))}</strong><p>${esc(T(desc))}</p>${more}</div>`;
const site=p=>{
  const id=encodeURIComponent(p.id);
  switch(p.source){
    case 'modrinth':return 'https://modrinth.com/'+(p.kind==='modpack'?'modpack/':p.loaders?.some(v=>['bukkit','spigot','paper','purpur'].includes(v))?'plugin/':'mod/')+id;
    case 'spigot':return 'https://www.spigotmc.org/resources/'+id+'/';
    case 'hangar':return 'https://hangar.papermc.io/'+encodeURIComponent(p.author)+'/'+id;
    case 'github':return 'https://github.com/'+p.id+'/releases';
    case 'curse':return /^https:\/\/www\.curseforge\.com\/minecraft\/mc-mods\/[\w-]+\/?$/.test(p.url)?p.url:'https://www.curseforge.com/minecraft';
    default:throw Error('Источник');
  }
};
const select=(id,label,opts,value)=>`<select id="ct-${id}" aria-label="${esc(T(label))}">${choices(opts,value)}</select>`;
const compact=n=>new Intl.NumberFormat(document.documentElement.lang||'ru',{notation:'compact',maximumFractionDigits:1}).format(n);
const numbers=p=>`<span class="ct-downloads" title="${esc(T(p.source==='github'?'Скачивания за 20 выпусков':'Скачивания'))}">${icon('download',14)}${esc(compact(p.downloads||0))}</span>`;
const versionInfo=p=>`<span class="ct-chip">${esc(p.kind==='modpack'?T('Сборки'):p.loaders?.length?p.loaders.slice(0,3).join(' · '):sources[p.source])}</span>`;
const warn=msg=>note(T(msg),'warn');
window.renderContent=function(box){
  const node=document.createElement('section');
  node.className='ct-shell';box.replaceChildren(node);
  node.innerHTML=spinner('Чтение библиотеки…');
  const current=()=>node.isConnected&&page==='content';
  const core=st.core, ver=st.version;
  const by=id=>node.querySelector('#ct-'+id);
  let inventory,rows=[],mode='discover',source='modrinth',kind='mod',order='downloads',category='',term='',compat=true,offset=0,ticket=0;
  let cacheKey='',cacheData=[];
  const busy=()=>task||!current();
  const canLoad=()=>source==='github'||source==='spigot';
  const managed=(i)=>inventory?.items.some(e=>e.source===i.source&&String(e.project)===String(i.id));
  const caution=()=>[
    st.running?warn('Перед изменениями остановите сервер.'):'',
    inventory.legacy?warn('Изменение папки mods нарушит проверку фиксированного набора UPDATE.bat. Обновляйте изменённый набор здесь.'):''
  ].join('');
  const gate=()=>`<div class="ct-caution">${caution()}</div>`;
  function paint(){
    if(!current())return;
    if(!inventory.folder){node.innerHTML=emptyBlock(core,'Нужен сервер с поддержкой модов или плагинов.');return}
    const shops=inventory.folder==='mods'?{modrinth:sources.modrinth,curse:sources.curse,github:sources.github}:
      {modrinth:sources.modrinth,...(['paper','purpur'].includes(core.toLowerCase())?{hangar:sources.hangar}:{}),spigot:sources.spigot,github:sources.github};
    const types={mod:inventory.folder==='mods'?'Моды':'Плагины',pack:'Сборки'};
    const direct=canLoad();
    const label=source==='github'?'Например, ViaVersion/ViaVersion':source==='spigot'?'Числовой ID ресурса':'Поиск по названию';
    const browse=mode==='discover';
    node.innerHTML=`<div class="ct-header"><div class="ct-tabs">
      ${button('discover','Каталог','search',browse?'ct-current':'')}
      ${button('library','Библиотека','box',browse?'':'ct-current')}<span>${inventory.items.length}</span>
      </div><span class="ct-server">${icon('server',16)}${esc(core)} · ${esc(ver)}</span></div>
      ${browse?`<form class="card ct-tools" id="ct-form">
        <div class="ct-searchrow">${select('source','Источник',shops,source)}
          <label class="search">${icon('search',17)}<input type="search" autocomplete="off" aria-label="${esc(T(label))}" placeholder="${esc(T(label))}" maxlength="120" id="ct-query" name="query" spellcheck="false" value="${esc(term)}"></label>
          <button type="submit" class="primary">${esc(T('Найти'))}</button></div>
        ${direct?'':`<div class="ct-filters">
          ${source==='modrinth'&&inventory.folder==='mods'?select('kind','Тип проекта',types,kind):''}
          ${source==='modrinth'?select('category','Категория',collections,category):''}
          ${select('sort','Порядок сортировки',{downloads:'По скачиваниям',updated:'Недавно обновлены',...(source==='modrinth'?{relevance:'По совпадению'}:{})},order)}
          <label class="ct-check"><input id="ct-compatible" type="checkbox" ${compat?'checked':''}>${esc(T('Подходит серверу'))}</label>
        </div>`}</form>`:
        `<div class="row wrap ct-libTools"><label class="search">${icon('search',16)}<input id="ct-libquery" name="local" autocomplete="off" type="search" placeholder="${esc(T('Поиск в библиотеке'))}" aria-label="${esc(T('Поиск в библиотеке'))}"></label>
          ${inventory.items.length?openBtn(inventory.folder,T(inventory.folder==='mods'?'Папка модов':'Папка плагинов')):''}${inventory.canUndo?button('undo','Откатить','backup','soft','',true):''}</div>${gate()}`}
      <div id="ct-output"></div>`;
    rules();
    if(browse)search();else library();
  }
  async function reload(){
    const t=++ticket;
    try{
      const inv=await request('contentList');
      if(!current()||t!==ticket)return;
      inventory=inv;paint();
    }catch(e){if(current()&&t===ticket)node.innerHTML=emptyBlock('Ошибка загрузки',e.message,button('retry','Повторить','refresh'))}
  }
  function grid(){
    if(!rows.length){
      by('output').innerHTML=emptyBlock('Ничего не найдено','Попробуйте изменить источник или фильтры.',offset?button('prev','Назад'):'');
      return;
    }
    const cards=rows.map((p,i)=>{
      const held=managed(p);
      return `<button type="button" data-cmd="details" data-n="${i}" class="ct-tile">
        <span class="ct-top">${picture(p)}
          <span class="ct-title"><strong title="${esc(p.title)}">${esc(p.title)}</strong><small>${esc(p.author)}</small></span>
          ${held?icon('check',16):icon('right',16)}
        </span>
        <span class="ct-desc">${esc(p.desc)}</span>
        <span class="ct-bottom">${held?`<span class="ct-chip ct-ok">${esc(T('Установлено'))}</span>`:versionInfo(p)}${numbers(p)}</span>
      </button>`;
    }).join('');
    by('output').innerHTML=`<div class="ct-grid">${cards}</div>${offset||rows.length===18?`<div class="ct-pager">${offset?button('prev','Назад'):''}<span>${T('Страница')} ${1+offset/18}</span>${rows.length===18?button('next','Далее','right'):''}</div>`:''}`;
  }
  async function search(){
    if(!current()||mode!=='discover')return;
    const t=++ticket;
    const out=by('output');
    if(source==='curse'&&!inventory.curse){
      out.innerHTML=emptyBlock('Ключ API','Для CurseForge задайте переменную CURSEFORGE_API_KEY с ключом, полученным для приложения, и перезапустите CraftPanel.');
      return;
    }
    if(canLoad()&&!term){out.innerHTML=emptyBlock(sources[source],source==='github'?'Укажите репозиторий в формате owner/repository.':'Введите ID ресурса с сайта SpigotMC.');return}
    const params={query:term,kind,sort:order,offset,compat,source,category};
    const key=JSON.stringify(params);
    if(key===cacheKey){rows=cacheData;grid();return}
    out.innerHTML=spinner('Подбираем проекты…');
    try{
      const data=await request('contentSearch',params);
      if(!current()||t!==ticket)return;
      rows=cacheData=data.items;cacheKey=key;grid();
    }catch(e){if(current()&&t===ticket)out.innerHTML=emptyBlock('Ошибка загрузки',e.message,button('retry','Повторить','refresh'))}
  }
  function library(){
    ++ticket;
    const term=by('libquery').value.toLowerCase();
    const tiles=inventory.items.map((f,i)=>{
      if(!(f.title+' '+f.name).toLowerCase().includes(term))return '';
      const state=f.enabled?'Активно':'Отключено';
      const sourceName=sources[f.source]||T('Локальный файл');
      return `<div class="ct-entry">
        <span class="ct-icon">${icon('box',22)}</span>
        <div class="grow"><strong>${esc(f.title||f.jarId||f.name)}</strong>
          <small title="${esc(f.name)}">${esc(f.name)}</small>
          <div class="ct-line"><span class="ct-state ${f.enabled?'ct-active':''}">${T(state)}</span>${esc(sourceName)} · ${esc(fileSize(f.size))}</div>
        </div>
        <div class="ct-actions">
        ${f.enabled&&f.source!=='github'?button('check','Обновить','refresh','soft',i,true):''}
        ${button(f.enabled?'off':'on',f.enabled?'Отключить':'Включить','',f.enabled?'soft':'primary',i,true)}
        ${button('remove','Удалить','','danger',i,true)}
        </div></div>`;
    }).join('');
    by('output').innerHTML=tiles?`<div class="card">${tiles}</div>`:term?emptyBlock('Ничего не найдено','Попробуйте изменить источник или фильтры.'):emptyBlock('В библиотеке пока пусто','Добавьте проект из каталога.',button('discover','Каталог','search'));
    rules();
  }
  async function mutate(op,data,label){
    if(busy())return;
    $('#dialog').close();
    task=T(label);rules();
    try{
      const result=await request(op,data);
      if(current()){mode='library';await reload()}
      if(result?.length>130)summary(T('Результат'),message(result));else toast(message(result));
    }catch(e){summary(T('Ошибка загрузки'),e.message)}
    finally{task='';rules()}
  }

  const depSummary=(v)=>{
    const parts=['required','incompatible'].map(type=>{
      const list=(v.deps||[]).filter(d=>d.type===type).map(d=>d.name||d.id);
      if(!list.length)return '';
      return `<small>${esc(T(type==='required'?'Обязательные':'Конфликты'))}</small><span>${esc(list.join(', '))}</span>`;
    }).join('');
    return parts||`<small>${T('Зависимости')}</small><span>${T('Не заявлены')}</span>`;
  };
  async function details(p){
    const t=++ticket;
    const external=['github','spigot'].includes(p.source);
    const images=(p.shots||[]).map(thumb).filter(Boolean);
    const versions=Array.isArray(p.versions)?p.versions:[];
    const intro=`<div class="ct-detail" data-ticket="${t}">
        <div class="ct-top">${picture(p,true)}<div class="ct-title"><strong>${esc(p.author)}</strong><small>${esc(sources[p.source])} · ${esc(p.license||T('Не указан'))}</small></div>${numbers(p)}</div>
        <p>${esc(p.desc)}</p>
        ${images.length?`<div class="ct-shots" aria-label="${T('Снимки экрана')}">${images.map(src=>`<img alt="" width="220" height="124" src="${src}" loading="lazy" referrerpolicy="no-referrer">`).join('')}</div>`:''}
        ${p.loaders?.length?`<small>${esc(T('Поддерживаемые ядра'))} · ${esc(p.loaders.join(' · '))}</small>`:''}
        ${versions.length?`<details><summary>${T('Совместимые версии')} · ${versions.length}</summary><small>${esc(versions.join(' · '))}</small></details>`:''}
        <div id="ct-releases">${spinner('Проверяем совместимость…')}</div></div>`;
    modal(p.title,intro,button('site','Сайт проекта','link'));
    const dialog=$('#dialog');
    dialog.querySelector('[data-cmd=site]').onclick=()=>request('projectSite',{url:site(p)}).catch(e=>{dialog.close();toast(e.message,true)});
    const view=dialog.querySelector('#ct-releases');
    const active=()=>current()&&ticket===t&&view.isConnected&&dialog.open;
    try{
      const data=await request('contentDetails',{source:p.source,project:p.id});
      if(!active())return;
      const list=data.releases;
      if(!list.length){view.innerHTML=warn(p.source==='spigot'?'В каталоге доступны релизы GitHub с контрольной суммой по ссылке автора. Другие загрузки доступны на странице проекта.':'Нет стабильных выпусков под это ядро и версию.');return}
      view.innerHTML=`<label class="stack">${T('Версия для установки')}<select id="ct-release">
        ${list.map((v,i)=>`<option value="${i}">${esc(v.label)} · ${esc(v.name)}</option>`).join('')}
        </select></label><div class="ct-values" id="ct-resolved"></div>
        ${external?warn('У GitHub нет сведений о версии игры. Сверьте совместимость и зависимости на странице автора. При установке проверяются SHA-256 и тип JAR.'):''}
        ${p.kind==='modpack'?warn('Сборки устанавливаются в пустую папку mods. Будут загружены серверные моды с Modrinth и новые текстовые конфиги. Скрипты, дополнительные загрузки и клиентские файлы пропускаются. Сверьте версию загрузчика.'):''}
        ${managed(p)?note(T('Компонент уже установлен. Для обновлений откройте библиотеку.')):''}${gate()}<small>${T('Серверные дополнения выполняют код при запуске. Выбирайте доверенных авторов.')}</small>`;
      const release=dialog.querySelector('#ct-release');
      const foot=dialog.querySelector('.modalfoot');
      const display=()=>{
        const chosen=list[Number(release.value)];
        dialog.querySelector('#ct-resolved').innerHTML=`<small>${T('Ядро')}</small><span>${esc(core)} · ${esc(ver)}</span><small>${T('Проверка')}</small><span>SHA-${chosen.hash?.length===40?'1':chosen.hash?.length===64?'256':'512'} · ${esc(fileSize(chosen.bytes))}</span>${depSummary(chosen)}`;
        foot.querySelector('[data-cmd=install]')?.remove();
        const same=inventory.items.some(e=>e.source===chosen.source&&String(e.project)===String(chosen.id));
        foot.insertAdjacentHTML('beforeend',button('install',same?'Установлено':'Установить',same?'check':'download',same?'soft':'primary','',!same));
        const install=foot.querySelector('[data-cmd=install]');
        if(same)install.disabled=true;
        else install.onclick=()=>mutate('contentInstall',{source:p.source,project:p.id,release:chosen.rel},'Устанавливаем файлы и зависимости…');
        rules();
      };
      release.onchange=display;display();
    }catch(e){if(active())view.innerHTML=warn(e.message)}
  }
  async function check(f){
    const t=++ticket;
    modal(T('Обновить'),spinner('Проверяем совместимость…'));
    const el=$('#dialog .ct-loading');
    const active=()=>current()&&ticket===t&&el.isConnected&&$('#dialog').open;
    try{
      const data=await request('contentCheck',{file:f.file});
      if(!active())return;
      if(data.current){summary(T('Без изменений'),T('Последняя версия уже установлена.'));return}
      modal(T('Доступно обновление'),`<div class="ct-detail"><strong>${esc(data.title)}</strong><p>${esc(f.name)} → ${esc(data.name)}</p><div class="ct-values">${depSummary(data)}</div>${gate()}</div>`,
        btn('agree',T('Обновить'),'download','primary','off'),()=>mutate('contentUpgrade',{file:f.file,release:data.rel},'Обновляем файлы…'));
    }catch(e){if(active())summary(T('Ошибка загрузки'),T(e.message))}
  }
  node.addEventListener('submit',e=>{
    e.preventDefault();e.stopPropagation();
    term=by('query').value.trim();offset=0;search();
  });
  node.addEventListener('input',e=>{if(e.target.id==='ct-libquery')library()});
  node.addEventListener('change',e=>{
    const v=e.target.value;
    switch(e.target.id){
      case 'ct-source':source=v;term='';kind='mod';category='';offset=0;order='downloads';paint();return;
      case 'ct-kind':kind=v;category='';offset=0;paint();return;
      case 'ct-category':category=v;break;
      case 'ct-sort':order=v;break;
      case 'ct-compatible':compat=e.target.checked;break;
      default:return;
    }
    term=by('query')?.value.trim()||'';offset=0;search();
  });
  node.addEventListener('click',async e=>{
    const b=e.target.closest('button[data-cmd]');if(!b||b.disabled)return;
    const a=b.dataset.cmd,n=Number(b.dataset.n),f=inventory?.items[n];
    switch(a){
      case 'discover':case 'library':mode=a;paint();break;
      case 'retry':inventory?search():reload();break;
      case 'details':await details(rows[n]);break;
      case 'prev':case 'next':offset=Math.max(0,offset+(a==='next'?18:-18));search();node.scrollIntoView({block:'start'});break;
      case 'check':await check(f);break;
      case 'undo':ask(T('Отменить последнее изменение?'),T('Восстановятся только файлы, затронутые последней операцией каталога.'),T('Откатить'),()=>mutate('contentRollback',{},'Подготовка отката…'),true);break;
      case 'remove':ask(T('Удалить дополнение?'),f.name+'. '+T('Файл будет помещён в резервную копию.'),T('Удалить'),()=>mutate('contentManage',{file:f.file,action:a},'Сохраняем изменения…'),true);break;
      case 'off':case 'on':await mutate('contentManage',{file:f.file,action:a},'Сохраняем изменения…');break;
    }
  });
  reload();
};
document.addEventListener('error',e=>{
  if(e.target instanceof HTMLImageElement && e.target.closest('.ct-shell,.ct-detail'))e.target.remove();
},true);
})();
