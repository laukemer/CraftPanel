'use strict';
const coreNames=['Vanilla','Bukkit','CraftBukkit','Spigot','Paper','Purpur','Pufferfish','Folia','Leaves','Fabric','Quilt','Forge','NeoForge','Sponge','Mohist','Arclight','Magma','Banner','Velocity','BungeeCord','Waterfall','Bedrock','PocketMine-MP','PowerNukkitX'];
const isUdpCore=s=>['Bedrock','PocketMine-MP','PowerNukkitX'].includes(s);
const isProxy=s=>['Velocity','BungeeCord','Waterfall'].includes(s);
const crumbs=(parent,child,back)=>`<div class="cp-crumb">${btn(back,'Назад','back','soft')}<span>${esc(parent)}</span>${icon('right',14)}<strong>${esc(child)}</strong></div>`;
Object.assign(paths,{back:'M19 12H5M12 5l-7 7 7 7',trash:'M3 6h18M9 6V3h6v3m-9 0 1 15h10l1-15M10 10v7m4-7v7',edit:'M15 5l4 4M4 20l5-1L21 7l-4-4L5 15z',upload:'M4 16v5h16v-5M12 16V3M6 9l6-6 6 6'});
function guardEdits(next){
  if(!isDirty())return next();
  const canSave=$('#editor')||$('#fileText')||$('#scheduleForm');
  modal('Несохранённые изменения','<p>Сохраните правки перед переходом или оставьте прежние значения.</p>',
    btn('abandon','Не сохранять','','danger')+(canSave?btn('agree','Сохранить','save','primary',$('#scheduleForm')?'free':'off'):''),
    ()=>{$('#dialog').close();if($('#editor'))saveEditor(next);else if($('#scheduleForm'))saveSchedule(next);else commitFile(next)});
  $('[data-act=abandon]').onclick=()=>{$('#dialog').close();next()};
}
let hubSection='',previousShelf='';
function startHub(box){
  hubSection='';previousShelf='';highlightWay('');
  const ways=[
   ['clean','Чистый сервер','Ядро, версия игры и правила','server'],
   ['packs','Модпаки','Modrinth, CurseForge или файл сборки','box'],
   ['themes','Готовые серверы','Выживание, мини-игры и лобби','layers'],
   ['link','Подключить папку','Найти ядро и миры на компьютере','folder'],
   ['restore','Из резервной копии','Развернуть ZIP в пустую папку','backup'],
   ['custom','Своё ядро','Выбрать серверный JAR','chip']
  ];
  box.innerHTML=crumbs('Библиотека','Создание сервера','hubBack')+
   '<div class="cp-tiles cp-ways">'+ways.map(([a,t,d,i],n)=>`<button class="cp-choice" data-act="way" data-name="${a}"><canvas aria-hidden="true"></canvas><div>${icon(i,23)}<span><strong>${t}</strong><small>${d}</small></span>${icon('right',18)}</div></button>`).join('')+'</div>';
  $$('.cp-ways canvas').forEach((el,i)=>drawTerrain(el,[1,11,8,7,3,13][i]));
}
function highlightWay(which){
  const selected=which==='packs'?'packShelf':which==='themes'||which==='templates'?'themeShelf':'';
  $$('#nav [data-act=packShelf],#nav [data-act=themeShelf],#nav [data-page=wizard]').forEach(b=>b.setAttribute('aria-current',(b.dataset.act||'')===selected?'page':'false'));
}
async function chooseWay(which,preset=null){
  if(task)return;
  if(which==='link')return importServer();
  if(which==='restore'){
    const zipPath=await request('pickBackup');if(!zipPath)return;
    const path=await request('pickNew');if(!path)return;
    return ask('Создать сервер из архива?',`${zipPath} → ${path}. Выбирайте только доверенный архив. При запуске сервер выполнит код из JAR и плагинов.`,'Распаковать',async()=>{
      task='Распаковка и проверка…';modal(task,'<div class="spinner"></div>');
      try{await request('backupClone',{zipPath,path,confirm:'IMPORT'});task='';await importServer(path)}
      catch(e){$('#dialog').close();toast(e.message,true)}
      finally{task=''}
    });
  }
  if(page!=='wizard')await libraryPage('wizard');
  previousShelf=preset?(preset.pack?'packs':'themes'):'';
  hubSection=which;highlightWay(previousShelf||which);document.body.classList.remove('menuOpen');$('#content').scrollTo(0,0);
  const title=({clean:'Чистый сервер',themes:'Готовые серверы',packs:'Модпаки',custom:'Своё ядро',templates:'Классические шаблоны',install:'Установка'})[which];
  $('#page').innerHTML=crumbs('Создание сервера',title,'hubBack')+'<div id="cp-stage"></div>';
  const box=$('#cp-stage');
  if(which==='packs')return renderPacks(box);
  if(which==='themes')return renderThemes(box);
  return window.renderWizard(box,preset||which);
}
function wizardBack(){
  if(task)return;
  if(!hubSection)return go('library');
  const back=()=>previousShelf?chooseWay(previousShelf):startHub($('#page'));
  if($('.wz-form'))return ask('Выйти из мастера?','Введённые параметры будут потеряны.','Выйти',back);
  back();
}
const backupSelection=()=>$$('.cp-archive input:checked').map(el=>el.value);
function renderCopies(box){
  const list=cat.backups,p=cat.policy, total=list.reduce((sum,b)=>sum+b.size,0);
  const rows=list.map(b=>{
    const id=`data-name="${esc(b.name)}"`;
    const label=b.name.replace(/^MC264-/,'').replace(/\.zip$/i,'');
    return `<div class="item cp-archive"><input aria-label="${esc(b.name)}" type="checkbox" value="${esc(b.name)}"><div class="grow">
      <strong>${esc(label)}</strong><small>${esc(b.date)} · ${size(b.size)} · ${b.hash?'SHA-256':'Без контрольной суммы'}</small></div>
      <div class="row wrap">${b.hash?btn('restore','Восстановить','backup','soft','off',id)+mini('verify','Проверить','shield',id)+mini('exportBackup','Экспорт','download',id):''}
      ${mini('renameBackup','Переименовать','edit',id)}${mini('deleteBackup','Удалить','trash',id)}</div></div>`;
  }).join('');
  box.innerHTML=`<div class="facts">${facts([['Сервер',st.title],['Копии',list.length],['Занято',size(total)],['По расписанию',p.backupAt||'Выкл.']])}</div>`+
    card('Архивы',`<div class="body cp-tight">${cat.storageError?note(cat.storageError,'warn'):`<div class="filepath">${esc(cat.storage)}</div>`}
    <div class="row wrap">${btn('backup','Создать копию','plus','primary',st.running?'ready':'off')+btn('importBackup','Импорт ZIP','upload','soft')+btn('storage','Хранение','settings','soft')}
    ${!p.folder?openBtn('backups','Папка'):''}</div></div>`+(list.length?`<div class="cp-select row"><label><input id="allCopies" type="checkbox"> Выбрать все</label>${btn('deleteSelected','Удалить выбранные','trash','text','','disabled')}</div>`+rows:empty('Архивов пока нет','backup')))+
    note((p.protect?'Перед восстановлением будет создана страховочная копия. ':'Защитная копия отключена. ')+'Восстановление создаёт отдельную папку и сохраняет исходный сервер.');
  if(!list.length)return;
  const update=()=>{const n=backupSelection().length;$('#allCopies').checked=n===list.length;$('#allCopies').indeterminate=n>0&&n<list.length;$('[data-act=deleteSelected]').disabled=!n};
  $('#allCopies').onchange=e=>{$$('.cp-archive input').forEach(el=>el.checked=e.target.checked);update()};
  $$('.cp-archive input').forEach(el=>el.onchange=update);
}
function storageDialog(){
  const p=cat.policy;let folder=null;
  modal('Хранение архивов',`<p id="chosenStorage" class="filepath">${esc(cat.storage||p.folder)}</p><div class="row wrap">${btn('folderChoose','Выбрать папку','folder','soft')+btn('folderReset','В папке сервера')}</div>
  <div class="fields"><label class="stack">Сжатие<select id="compression">${options({Fastest:'Быстрое',Optimal:'Плотное',NoCompression:'Без сжатия'},p.compression)}</select></label>
  <label class="stack">Копий по расписанию<input type="number" id="keep" min="1" max="100" required value="${p.keep}"></label></div>
  <label class="field toggle"><span>Копия перед восстановлением</span><input id="protect" type="checkbox" ${p.protect?'checked':''}></label>
  <p>Старые автоматические архивы сверх лимита отправятся в корзину после успешного копирования. Ручные останутся. При выборе другой папки прежние архивы не перемещаются.</p>`,btn('agree','Сохранить','save','primary'),()=>{
    if(!$('#keep').reportValidity())return;
    const data={compression:$('#compression').value,keep:Number($('#keep').value),protect:$('#protect').checked,folder};
    $('#dialog').close();run('Сохранение…','vaultSettings',data);
  });
  $('[data-act=folderChoose]').onclick=async()=>{try{const p=await request('pickStorage');if(p){folder=p;$('#chosenStorage').textContent=p}}catch(e){toast(e.message,true)}};
  $('[data-act=folderReset]').onclick=()=>{folder='';$('#chosenStorage').textContent=cat.location+'\\backups'};
}
function renderAutomation(box){
  const p=cat.policy;
  const time=(key,title)=>`<label class="stack">${title}<input type="time" name="${key}" value="${esc(p[key])}"></label>`;
  const check=(key,title)=>`<label class="field toggle">${title}<input type="checkbox" name="${key}" ${p[key]?'checked':''}></label>`;
  box.innerHTML=card('Ежедневные задачи',`<form id="scheduleForm" class="body"><p>По местному времени, пока CraftPanel открыт. Очистите поле времени для отключения задачи. Пропущенные задачи не запускаются задним числом.</p>
    <div class="fields">${time('startAt','Запуск сервера')+time('backupAt','Резервная копия')+time('commandAt','Команда в консоли')}
    <label class="stack">Команда Minecraft<input name="command" maxlength="300" value="${esc(p.command)}" placeholder="say Всем привет"></label>
    ${check('restart','Перезапуск после сбоя')+(st.legacy?check('local','Запуск только на этом ПК'):'')}</div>
    <p>До трёх перезапусков за 10 минут. Для команд доступны say, time, weather, list, tellraw, title, save-all, gamerule, effect, give, tp и другие игровые команды. На работающем сервере Java панель запрашивает сохранение мира перед копированием.</p>
    <button class="primary" type="submit">Сохранить расписание</button></form>`)+
    card('Журнал планировщика',cat.scheduleLog.length?`<pre class="report">${esc(cat.scheduleLog.join('\n'))}</pre>`:empty('Событий пока нет','time'));
  $('#scheduleForm').onsubmit=e=>{e.preventDefault();saveSchedule()};
}
function saveSchedule(after){
    const form=$('#scheduleForm');if(!form.reportValidity())return;
    const data=Object.fromEntries(new FormData(form));data.restart=form.elements.restart.checked;data.local=!!form.elements.local?.checked;data.confirm='SCHEDULE';
    ask('Применить расписание?',`${st.title}. Учитывайте, что запланированный запуск может сделать сервер доступным в сети, а команды будут выполняться с правами консоли.`,'Сохранить',async()=>{
      if(await run('Сохранение…','scheduleSave',data)){
        cat=await request('catalog');
        if(after)after();else renderAutomation($('#page'));
      }
    });
}

let fileSelection,openRevision=0;
window.extraDirty=()=>!!$('#fileText')&&$('#fileText').value!==fileSelection?.initial||!!$('#scheduleForm')&&[...$('#scheduleForm').elements].some(el=>el.name&&(el.type==='checkbox'?el.checked!==el.defaultChecked:el.value!==el.defaultValue));
async function renderFiles(box,relative='',asText=false){
  const revision=++openRevision;
  box.innerHTML='<div class="splash"><i class="spinner"></i></div>';
  const parent=relative.split('/').slice(0,-1).join('/');
  try{
    const reply=await request(asText?'fileRead':'fileList',{relative});
    if(page!=='files'||revision!==openRevision)return;
    const nav=relative?crumbs(st.title,relative,'fileBack'):'';
    fileSelection={relative,parent,hash:reply.hash};
    if(asText){
      box.innerHTML=nav+card('Редактор',`<div class="cp-code"><pre id="syntax" aria-hidden="true"></pre><textarea id="fileText" spellcheck="false" aria-label="Содержимое файла" wrap="off"></textarea></div>`,btn('fileSave','Сохранить','save','primary','off'));
      const editor=$('#fileText'),pre=$('#syntax');editor.value=reply.text;fileSelection.initial=editor.value;
      const paint=()=>{
        pre.innerHTML=editor.value.split('\n').map(l=>{
          if(/^\s*(#|\/\/|;)/.test(l))return `<i>${esc(l)}</i>`;
          const m=l.match(/^(\s*[^=:\n]+?)(\s*[=:])(.*)$/);
          return m?`<b>${esc(m[1])}</b>${esc(m[2])}<span>${esc(m[3])}</span>`:esc(l);
        }).join('\n')+'\n';
      };
      editor.onscroll=()=>{pre.scrollTop=editor.scrollTop;pre.scrollLeft=editor.scrollLeft};editor.oninput=paint;paint();
    }else{
      const rows=reply.rows.map(x=>`<div class="item"><div class="metricIcon ${x.folder?'mint':'blue'}">${icon(x.folder?'folder':'file',19)}</div><div class="grow"><strong>${esc(x.name)}</strong><small>${x.folder?'Папка':size(x.size)}</small></div>
        ${x.name==='server.properties'?btn('editProps','Настройки','settings','soft'):(x.folder||x.editable)?btn(x.folder?'fileDir':'fileText',x.folder?'Открыть':'Редактор',x.folder?'right':'edit','soft','',`data-name="${esc(x.name)}"`):''}</div>`).join('');
      box.innerHTML=nav+card('Файлы сервера',`<div class="body cp-tight"><input id="fileFilter" type="search" aria-label="Поиск по папке" placeholder="Поиск по папке"><small>${reply.limited?'Первые 500 записей. ':''}Служебные и закрытые пути скрыты. Текстовые настройки до 96 КБ.</small></div>`+(rows||empty('В папке нет доступных файлов','folder')),openBtn());
      if(!relative)window.packPanel(box);
      $('#fileFilter').oninput=e=>$$('.files .item').forEach(el=>el.hidden=!el.querySelector('strong').textContent.toLowerCase().includes(e.target.value.toLowerCase()));
    }
    rules();
  }catch(e){if(page==='files'&&revision===openRevision){fileSelection={parent};box.innerHTML=btn('fileBack','Назад','back')+note(e.message,'warn')}}
}
async function commitFile(next){
  const {relative,hash}=fileSelection;
  if(await run('Сохранение…','fileSave',{relative,hash,text:$('#fileText').value})){
    if(next)next();else await renderFiles($('#page'),relative,true);
  }
}
const samples=new Map();
function trackSample(){
  if(!activeId||!st)return;
  const history=samples.get(activeId)||[];
  if(history.length&&history.at(-1).session!==st.session)history.length=0;
  if(!st.running){samples.delete(activeId);return}
  if(!history.length||Date.now()-history.at(-1).time>1300){
    history.push({time:Date.now(),session:st.session,cpu:st.cpu,ram:st.ram/1073741824});
    if(history.length>90)history.shift();samples.set(activeId,history);
  }
  if(page==='home')paintGraphs();
}
function renderCharts(box){
  if(!st.running)return;
  box.insertAdjacentHTML('beforeend',`<div class="cp-charts">${['cpu','ram'].map(k=>card(k==='cpu'?'CPU · %':'RAM · ГБ',`<canvas data-graph="${k}" width="600" height="90"></canvas>`,'<small>Текущий сеанс</small>')).join('')}</div>`);
  paintGraphs();
}
function paintGraphs(){
  const data=samples.get(activeId)||[];
  $$('[data-graph]').forEach(c=>{
    const ctx=c.getContext('2d'),key=c.dataset.graph,css=getComputedStyle(c);
    ctx.clearRect(0,0,c.width,c.height);ctx.strokeStyle=css.getPropertyValue('--stroke');
    for(let i=12;i<89;i+=24){ctx.beginPath();ctx.moveTo(20,i);ctx.lineTo(580,i);ctx.stroke()}
    const peak=key==='cpu'?100:Math.max(st.heap||1,...data.map(p=>p.ram));
    ctx.beginPath();ctx.strokeStyle=css.getPropertyValue('--accent');ctx.lineWidth=2;
    data.forEach((v,i)=>{if(v[key]!=null)ctx.lineTo(20+560*i/89,84-78*v[key]/peak)});ctx.stroke();
  });
}
function showLogGuide(lines){
  const cases=[
    [/BindException|Failed to bind to port|Address already in use/i,'Конфликт порта','Проверьте порт в разделе «Сеть». У каждого одновременно запущенного сервера должен быть свой порт.'],
    [/UnsupportedClassVersionError|class file version .*recognizes|requires Java \d+/i,'Версия Java','Проверьте требования ядра и модов. Установите нужную версию Java через панель.'],
    [/OutOfMemoryError|Could not reserve enough space|insufficient memory/i,'Нехватка памяти','Сверьте лимит JVM со свободной памятью компьютера и количеством работающих серверов.'],
    [/Incompatible mods|ModResolutionException|requires (?:version|any version)|Missing or unsupported mandatory dependencies|could not load plugin/i,'Дополнения','Проверьте версии модов, их зависимости и соответствие загрузчику в каталоге.'],
    [/Can't keep up!|A single server tick took|ServerHangWatchdog/i,'Долгий тик','Запросите TPS и время тика. Проверьте генерацию чанков, число сущностей и нагрузку других серверов.'],
    [/session\.lock.*(used|lock)|is locked \(possibly|OverlappingFileLockException/i,'Мир занят','Убедитесь, что этот мир не открыт другим процессом. Дождитесь сохранения и штатного завершения игры.'],
    [/AccessDeniedException|Access is denied|Permission denied/i,'Отказ в доступе','Проверьте права на папку, доступность диска и блокировку файлов другими программами.'],
    [/No space left on device|not enough space on the disk|недостаточно места/i,'Диск заполнен','Освободите место для мира и архивов до следующего запуска.'],
    [/failed to load data ?packs|failed to load function|couldn.t load tag/i,'Ошибка пакета данных','Сверьте версию пакета с версией мира. Проверьте детали в журнале перед изменением данных.']
  ];
  const found=cases.flatMap(([rx,label,hint])=>{
    const matches=lines.filter(line=>rx.test(line)&&logParts(line).type!=='chat');
    if(!matches.length)return [];
    return ['<section><strong>'+esc(label)+' · '+matches.length+'</strong><p>'+esc(hint)+'</p><pre class="report">'+esc(matches.at(-1).slice(0,420))+'</pre></section>'];
  });
  const errors=lines.filter(l=>logParts(l).type==='error');
  modal('Анализ журнала','<p>Проверено строк — '+lines.length+'. Ошибок ERROR и FATAL — '+errors.length+'.</p>'+
    (found.join('')||note('Знакомые причины не обнаружены. Проверьте подробности в журнале.'))+
    (errors.length?'<details><summary>Последние ошибки</summary><pre class="report">'+esc(errors.slice(-6).map(v=>v.slice(0,400)).join('\n'))+'</pre></details>':''));
}
async function platformAction(a,b){
  const name=b.dataset.name;
  switch(a){
    case 'logGuide':showLogGuide(page==='logs'?fileLines:st.log);break;
    case 'engine':
      if(['Vanilla','Fabric','Quilt','Forge','NeoForge','CraftBukkit','Spigot','Paper','Purpur','Leaves','Pufferfish','Folia'].includes(st.core))go('migrate');
      else await window.openEngine();break;
    case 'hubBack':wizardBack();break;
    case 'way':await chooseWay(name);break;
    case 'packShelf':await chooseWay('packs');break;
    case 'themeShelf':await chooseWay('themes');break;
    case 'importBackup':{
      const zipPath=await request('pickBackup');if(!zipPath)break;
      ask('Импортировать архив?',zipPath+'. Для файла без исходной SHA-256 будет рассчитана новая сумма. Выбирайте доверенные архивы.','Импорт',()=>run('Проверка…','vaultImport',{zipPath}));break;
    }
    case 'exportBackup':{
      const exportPath=await request('pickExport');if(exportPath)await run('Экспорт…','vaultExport',{name,exportPath});break;
    }
    case 'renameBackup':modal('Переименовать архив',`<label class="stack">Название<input id="renameLabel" required maxlength="75" value="${esc(name.slice(6,-4))}"></label>`,btn('agree','Сохранить','save','primary'),()=>{
      const label=$('#renameLabel').value;if(!$('#renameLabel').reportValidity())return;
      $('#dialog').close();run('Переименование…','vaultRename',{name,label});
    });break;
    case 'deleteBackup':case 'deleteSelected':{
      const names=name?[name]:backupSelection();if(!names.length)break;
      ask('Переместить в корзину?',`${st.title} · ${names.length}\n${names.join('\n')}\nФайлы проверки SHA-256 тоже будут убраны.`,'В корзину',()=>run('Удаление…','vaultDelete',{names,confirm:'DELETE'}),true);break;
    }
    case 'storage':storageDialog();break;
    case 'fileBack':guardEdits(()=>renderFiles($('#page'),fileSelection.parent));break;
    case 'fileDir':case 'fileText':await renderFiles($('#page'),[fileSelection.relative,name].filter(Boolean).join('/'),a==='fileText');break;
    case 'fileSave':await commitFile();break;
    case 'editProps':go('settings');break;
    case 'worldImport':{
      const worldPath=await request('pickWorld');if(!worldPath)break;
      modal('Импорт мира',`<p class="filepath">${esc(worldPath)}</p><label class="stack">Новое имя папки<input maxlength="60" required id="worldLabel" value="${esc(worldPath.split('\\').at(-1))}"></label>${note('Выберите доверенный мир, закрытый в игре. Датапаки могут выполнять игровые команды.','warn')}`,btn('agree','Копировать','plus','primary'),()=>{const label=$('#worldLabel').value;if(!label.trim())return;$('#dialog').close();run('Импорт мира…','worldImport',{worldPath,label})});break;
    }
    default:return false;
  }
  return true;
}
