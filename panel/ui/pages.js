let fileLines=[],logVersion=0,editGroup='',editMode='',before={},lastCheck='',lastDiagnosis='',lastPlan;
const profileLabels={View:'Дальность, чанков',Sim:'Симуляция, чанков',Heap:'Память Java, ГБ',Cpu:'Логические процессоры Java',Lod:'Дальность LOD, чанков',Threads:'Потоки Distant Horizons',Ratio:'Доля времени потока',Rate:'Запросы генерации',Speed:'Лимит на игрока, КБ/с',Total:'Общий лимит, КБ/с'};
const hints={
 'Основные':'Изменения вступят в силу при запуске. В хардкоре действует сложный уровень. Для смены режима у вернувшихся игроков включите «Задавать режим при входе».',
 'Доступ':'При смене проверки аккаунтов меняются UUID игроков. Перед этим создайте резервную копию. При отключённой проверке есть риск подмены ников.',
 'Генерация':'Тип мира и генерация структур учитываются при создании мира. Сохранение формы не сбрасывает текущий мир.',
 'Система':'Изменения вступят в силу при запуске. Для стабильной работы оставьте защиту от зависания включённой.',
 'Ресурсы':'Ссылка на набор ресурсов передаётся игрокам. Используйте общедоступный HTTPS-адрес без приватных ключей.',
 'Профили':'Каждый профиль применяется и в панели, и в соответствующем START.bat. Локальный BAT использует Balanced. Сохранённый режим панели настраивается отдельно в разделе «Производительность». Сетевые ограничения и защита мира сохраняются.'
};
function propertyLabel(key,value){
  if(/^[0-3]$/.test(value)){
    if(key==='gamemode')return translate(['survival','creative','adventure','spectator'][value]);
    if(key==='difficulty')return translate(['peaceful','easy','normal','hard'][value]);
  }
  return translate(value);
}
function translate(v){return ({default:'Обычный',flat:'Суперплоский',largeBiomes:'Крупные биомы',amplified:'Расширенный',survival:'Выживание',creative:'Творческий',adventure:'Приключение',spectator:'Наблюдатель',peaceful:'Мирная',easy:'Лёгкая',normal:'Нормальная',hard:'Сложная','minecraft:normal':'Обычный','minecraft:flat':'Суперплоский','minecraft:amplified':'Расширенный','minecraft:large_biomes':'Крупные биомы','minecraft:single_biome_surface':'Один биом'})[v]||v}
function renderExtra(box){
  switch(page){
    case 'console':
      const shortcuts=isProxy(st.core)?[[st.core==='Velocity'?'glist all':'glist','Список игроков']]:isUdpCore(st.core)?[['list','Список игроков'],['help','Помощь']]:[['list','Список игроков'],[Number.parseInt(st.version,10)>=26?'time query minecraft:day':'time query daytime','Время мира'],...(st.legacy?[['chunky progress','Статус Chunky']]:[]),['whitelist list','Белый список'],['banlist players','Баны']];
      box.innerHTML=consoleCard()+`<div class="row wrap shortcuts">${shortcuts.map(([cmd,label])=>btn('short',label,'','soft','ready',`data-command="${cmd}"`)).join('')}${btn('logGuide','Анализ ошибок','search','soft')}<span id="perf"></span></div>`;
      updateConsole();break;
    case 'players':
      box.innerHTML=`<div id="playerNote"></div>`+card('Список игроков <span id="playerInfo"></span>',`<div class="filters"><label class="search">${icon('search',17)}<input type="search" id="playerQuery" placeholder="Поиск по нику" aria-label="Поиск по нику"></label>
        <select id="playerFilter" aria-label="Группа игроков">${options({all:'Все игроки',online:'В сети',ops:'Операторы',bans:'Заблокированы',whitelist:'Белый список'})}</select></div><div id="playerList"></div>`,btn('user','По нику','plus','primary'));
      updatePlayers();break;
    case 'logs':
      box.innerHTML=card('Журнал сервера',`<div class="filters"><select id="filename" aria-label="Файл журнала">${options(Object.fromEntries(cat.logs.map(l=>[l.name,l.name+' · '+size(l.size)])),st.logFile||'latest.log')}</select>${filterBar()}${mini('logGuide','Анализ ошибок','search')+mini('reloadLog','Перечитать файл','refresh')}${mini('copy','Копировать видимые записи','copy')}</div>
      <div class="terminal" role="region" aria-label="Записи журнала" tabindex="0"></div><div class="logfoot">Последние 3 500 строк файла. Для живого потока откройте консоль.</div>`,openBtn('logs','Папка журналов'),'terminalCard');
      loadLog();break;
    case 'settings':
      if(!editMode||!st.profiles[editMode])editMode=selected==='LOCAL'?'BALANCED':st.profiles[selected]?selected:'PERFORMANCE';
      renderEditor();break;
    case 'world':{
      const dims={overworld:'Обычный мир',the_nether:'Незер',the_end:'Энд'};
      box.innerHTML=`<div id="worldInfo" class="facts"></div>`+
      card('Предварительная генерация',`<div class="body">
        <p>Chunky подготовит чанки по кругу с центром в X 0, Z 0. Сначала рассчитайте время и место на диске.</p>
        <div class="fields"><label class="stack">Измерение<select id="dimension">${options(dims,'overworld')}</select></label>
        <label class="stack">Радиус в блоках<input id="radius" required type="number" min="16" max="1000000" step="1" value="2000"></label></div>
        <div class="row wrap">${btn('plan','Рассчитать','layers','primary','free')+btn('pause','Пауза','pause','','ready')+btn('continue','Продолжить','play','','ready')+btn('progress','Статус','pulse','','ready')}</div>
        <div id="estimate"></div><div id="chunkLog"></div></div>`,openBtn('world','Папка мира'))+
      card('Создание нового мира',`<div class="body">${note('Мир будет заменён вместе с инвентарями и прогрессом. Старый мир и проверенный ZIP останутся в backups. Настройки, права и моды сохранятся.','warn')}
        <div class="row wrap alignEnd"><label class="stack grow">Сид нового мира<input id="seed" autocomplete="off" maxlength="128" placeholder="Пустое поле — случайный сид"></label>${btn('reset','Заменить мир','refresh','danger','backup')}</div>
        <p>Для замены остановите сервер. Потребуется подтверждение RESET и свободный слот для копии.</p></div>`,'','risk');
      updateDetails();break;
    }
    case 'copies':return renderCopies(box);
    case 'mods':
      box.innerHTML=card('Установлено <span>'+cat.mods.length+'</span>',`<div class="body">
        <p>Обновление сохраняет Minecraft 26.4 и локальный Trail Ping. Перед заменой модов сервер создаст копию и проверит запуск в отдельной папке.</p>
        <div class="row wrap">${btn('check','Проверить обновления','refresh','soft','free')+btn('update','Обновить моды','download','primary','backup')}</div>
        <pre id="changes" class="report" ${lastCheck?'':'hidden'}>${esc(lastCheck)}</pre></div>`+
        cat.mods.map(m=>`<div class="item"><div class="metricIcon blue">${icon('box',21)}</div><strong class="grow">${esc(m.name)}</strong>${m.name.startsWith('TrailPing')?'<span class="tag">Локальный</span>':''}<small>${size(m.size)}</small></div>`).join(''),openBtn('mods','Папка модов'));
      break;
    case 'network':
      box.innerHTML=`<div id="systemInfo" class="facts"></div>`+
        card('Подключение и запуск',`<div class="body">
        <p>Сервер выбирает адрес Radmin VPN при запуске. Без активного адаптера он доступен только на этом компьютере. Сетевыми параметрами управляет Run.ps1.</p>
        <div class="rows" id="sysRows"></div>
        <div class="row wrap">${btn('diagnostics','Запустить диагностику','pulse','primary','free')+btn('firewall','Брандмауэр Radmin','shield','','free')}</div>
        <pre id="diagnosis" class="report" ${lastDiagnosis?'':'hidden'}>${esc(lastDiagnosis)}</pre></div>`,openBtn('config','Конфигурация'));
      updateDetails();break;
  }
}
function facts(rows){
  return rows.map(([l,v])=>`<div class="card"><small>${esc(l)}</small><strong>${esc(v)}</strong></div>`).join('');
}
function updateDetails(){
  if(page==='world'){
    replace($('#worldInfo'),facts([['Мир',cat.world?'world':'Не найден'],['Режим',translate(st.props.gamemode)],['Хардкор',st.props.hardcore==='true'?'Включён':'Выключен'],['Свободно',gb(st.free)+' ГБ']]));
    const lines=st.log.filter(l=>/\[Chunky\]|Chunky >/i.test(l)).slice(-4);
    replace($('#chunkLog'),lines.length?`<pre class="report">${esc(lines.join('\n'))}</pre>`:'');
  } else {
    replace($('#systemInfo'),facts([['Состояние',statusText()],['Процесс Java',st.running?'PID '+st.javaPid:(cat.java?'Java 25':'Не найден')],['Подключение',st.address.startsWith('127.')?'Локально':'Radmin VPN'],['Сеть',st.address]]));
    const pairs=[['Папка',cat.location],['Диспетчер',st.managed?'Подключён':st.running?'Нет связи':'Не запущен'],['Проверка аккаунтов',st.props['online-mode']==='true'?'Включена':'Выключена'],['RCON и Query','Отключаются при запуске'],['Активный профиль',st.running?modes[st.mode]:'—']];
    replace($('#sysRows'),pairs.map(([l,v])=>`<div><span>${l}</span><strong>${esc(v)}</strong></div>`).join(''));
  }
}
async function loadLog(){
  const name=$('#filename')?.value,v=++logVersion;
  if(!name){fileLines=[];writeLog([],true);return}
  $('.terminal').textContent='Чтение журнала…';
  try {
    const data=await request('log',{name});
    if(v!==logVersion||page!=='logs')return;
    fileLines=data.lines;writeLog(fileLines,true);
  }catch(e){if(page==='logs'&&v===logVersion)$('.terminal').textContent=e.message}
}
function editorValues(){
  const values={};
  for(const el of $$('#editor [name]'))values[el.name]=el.type==='checkbox'?String(el.checked):el.value;
  return values;
}
function isDirty(){return !!window.extraDirty?.()||!!$('#editor')&&Object.entries(editorValues()).some(([k,v])=>v!==String(before[k]))}
function changeProfile(el){
  const next=el.value;
  if(isDirty()){
    el.value=editMode;
    guardEdits(()=>{editMode=next;renderEditor()});
  }else{editMode=next;renderEditor()}
}
function editorGroups(){
  const all={
    'Основные':['settings','Слоты, режим и сложность'],
    'Список серверов':['listing','Название и значок в Minecraft'],
    'Производительность':['bolt','Режим запуска, чанки и JVM'],
    'Профили':['layers','Настройки старых профилей BAT'],
    'Java и память':['chip','Среда запуска и лимит памяти'],
    'Правила мира':['users','PvP и командные блоки'],
    'Мобы':['heart','Появление, поведение и добыча'],
    'Доступ':['shield','Аккаунты и права'],
    'Генерация':['globe','Тип мира и структуры'],
    'Система':['server','Производительность и сеть'],
    'Ресурсы':['box','Наборы ресурсов']
  };
  const visible=g=>{
    if(g==='Список серверов')return !isUdpCore(st.core)&&!isProxy(st.core);
    if(g==='Производительность')return st.canTune;
    if(g==='Мобы')return st.canMobs;
    if(g==='Профили')return st.legacy;
    if(g==='Java и память')return !st.legacy&&st.major;
    if(g==='Правила мира')return !schema.pvp&&!schema['enable-command-block'];
    return Object.entries(schema).some(([k,a])=>a[1]===g&&Object.hasOwn(st.props,k));
  };
  return Object.fromEntries(Object.entries(all).filter(([g])=>visible(g)));
}
function renderEditor(){
  const profile=editGroup==='Профили',src=profile?st.profiles[editMode]:st.props;
  before={...src};
  const meta=editorGroups(),groups=Object.keys(meta);
  if(!groups.includes(editGroup)){
    editGroup='';
    $('#page').innerHTML='<div class="cp-tiles">'+groups.map(g=>`<button class="cp-choice" data-act="group" data-name="${g}">${icon(meta[g][0],22)}<span><strong>${serverLabel(g)}</strong><small>${serverLabel(meta[g][1])}</small></span>${icon('right',17)}</button>`).join('')+`<button class="cp-choice" data-page="migrate">${icon('layers',22)}<span><strong>Версия и ядро</strong><small>Сборка, совместимость и откат</small></span>${icon('right',17)}</button>`+(window.updateChoices?.()||'')+'</div>';
    return;
  }
  const tabs=groups.map(g=>btn('group',serverLabel(g),'',g===editGroup?'current':'','',`data-name="${g}"`)).join('');
  const header=crumbs('Настройки',serverLabel(editGroup),'settingsBack')+`<div class="tabs">${tabs}</div>`;
  if(editGroup==='Список серверов')return renderListing(header);
  if(editGroup==='Производительность')return renderPerformance(header);
  if(['Java и память','Правила мира','Мобы'].includes(editGroup))return renderServerConfig(header);
  const def=profile?Object.fromEntries(Object.entries(profileLabels).map(([k,t])=>[k,[t,editGroup,...st.limits[k]]])):schema;
  const fields=Object.entries(def).filter(([k,a])=>a[1]===editGroup&&Object.hasOwn(src,k)).map(([k,a])=>{
    const v=String(src[k]),title=`<span>${esc(serverLabel(a[0]))}<small>${esc(k)}</small></span>`;
    if(a.length===2)return `<label class="field toggle">${title}<input type="checkbox" name="${k}" ${v==='true'?'checked':''}></label>`;
    let input;
    if(k==='motd')input=`<textarea class="listing-motd" name="motd" rows="2" maxlength="256" autocomplete="off">\n${esc(v)}</textarea>`;
    else if(a.length===3)input=`<input name="${k}" type="text" value="${esc(v)}" maxlength="${a[2]}" autocomplete="off">`;
    else if(typeof a[2]==='number') input=`<input type="number" required name="${k}" min="${a[2]}" max="${a[3]}" step="${k==='Ratio'?'0.01':'1'}" value="${esc(v)}">`;
    else input=`<select name="${k}">${options(Object.fromEntries([...new Set([...a.slice(2),v])].map(o=>[o,propertyLabel(k,o)])),v)}</select>`;
    return `<label class="field">${title}${input}</label>`;
  }).join('');
  const profileBar=profile?`<select aria-label="Профиль" id="profileMode">${options({PERFORMANCE:modes.PERFORMANCE,BALANCED:modes.BALANCED,ULTRA_DISTANCE:modes.ULTRA_DISTANCE},editMode)}</select>`:'';
  const seedLink=editGroup==='Генерация'&&pages.seeds?`<button data-page="seeds" type="button" class="soft">${icon('globe',16)}${serverLabel('Каталог сидов')}</button>`:'';
  $('#page').innerHTML=header+card(editGroup,
    `<form id="editor"><div class="body"><p>${serverLabel(hints[editGroup])}</p>${st.running?note('Остановите сервер перед сохранением.','warn'):''}<div class="fields">${fields}</div></div>
    <div class="actions">${btn('discard','Отменить изменения')}<button class="primary" data-rule="off">${icon('save',16)}Сохранить</button></div></form>`,profileBar||seedLink);
  rules();
}
function saveEditor(after){
  if(!$('#editor')?.reportValidity())return;
  if(editGroup==='Список серверов')return saveListing(after);
  if(editGroup==='Java и память')return saveServerRuntime(after);
  if(editGroup==='Производительность')return savePerformance(after);
  const profile=editGroup==='Профили',values=editorValues();
  const diff=Object.fromEntries(Object.entries(values).filter(([k,v])=>v!==String(before[k])));
  if(!Object.keys(diff).length)return toast('Изменений нет.');
  const payload={mode:editMode,values:diff,before};
  const save=async()=>{if(await run('Сохранение настроек…',profile?'profile':'settings',payload))after?.()};
  if(['online-mode','hardcore','white-list','enforce-secure-profile','op-permission-level','enforce-whitelist','enable-command-block','pvp'].some(k=>k in diff)){
    const warning=diff['enable-command-block']==='true'?' Командные блоки в загруженных чанках смогут выполнять команды сервера.':'';
    ask('Изменить правила сервера?',hints[editGroup]+warning+' Предыдущий файл будет сохранён в backups.','Сохранить',save,true);
  }
  else save();
}


async function extraAction(a,b){
  const n=b.dataset.name;
  switch(a){
    case 'short':return command(b.dataset.command);
    case 'performance':
      go('settings');
      if(page==='settings'){editGroup='Производительность';renderEditor()}
      break;
    case 'settingsBack':guardEdits(()=>{editGroup='';renderEditor()});break;
    case 'group':{
      if(n===editGroup)return;
      const change=()=>{editGroup=n;renderEditor()};
      guardEdits(change);break;
    }
    case 'discard':renderEditor();break;
    case 'reloadLog':{
      const current=$('#filename').value;cat=await request('catalog');
      if(page==='logs'){
        $('#filename').innerHTML=options(Object.fromEntries(cat.logs.map(l=>[l.name,l.name+' · '+size(l.size)])),current);
        await loadLog();
      }
      break;
    }
    case 'backup':return run('Создание и проверка копии…','backup',{session:st.session},true);
    case 'verify':return run('Проверка SHA-256…','verify',{name:n});
    case 'restore':return ask('Восстановить копию?',n+' будет распакован в новую папку restored рядом с миром. Текущий сервер останется на месте.','Восстановить',()=>run('Восстановление копии…','restore',{name:n,confirm:n},true));
    case 'reset':{
      const seed=$('#seed').value.trim();
      return ask('Заменить мир?',(seed?'Сид — '+seed+'. ':'Будет выбран случайный сид. ')+'Прогресс и инвентари начнутся с нуля. Перед заменой сервер создаст полную копию. Старый мир останется в backups.','Создать новый мир',confirm=>run('Создание мира…','reset',{seed,confirm},true),true,'RESET');
    }
    case 'pause':case 'progress':return run('Запрос Chunky…',a);
    case 'continue':{
      const dim=$('#dimension').value;
      return ask('Продолжить генерацию?',`Chunky продолжит предыдущую задачу в ${dim} с её сохранённым радиусом.`,'Продолжить',()=>run('Возобновление Chunky…','continue',{dim,confirm:'YES'}));
    }
    case 'plan':{
      if(!$('#radius').reportValidity())return;
      const dim=$('#dimension').value,radius=Number($('#radius').value);
      const p=await request('plan',{radius});
      if(page!=='world'||dim!==$('#dimension').value||radius!==Number($('#radius').value))return;
      lastPlan={radius,dim};
      $('#estimate').innerHTML=`<div class="facts">${facts([['Чанков',num(p.Chunks)],['Время, ч',num(p.MinHours,2)+' – '+num(p.MaxHours,2)],['Объём',size(p.Low)+' – '+size(p.High)],['Нужно места',size(p.Required)]])}</div>`+
        (p.Free>=p.Required?btn('generate','Начать генерацию','play','primary','ready'):note('Недостаточно места для генерации и резервной копии.','warn'));
      rules();break;
    }
    case 'generate':{
      const {dim,radius}=lastPlan;
      return ask('Начать генерацию?',`Измерение ${dim}, радиус ${radius} блоков. Это увеличит нагрузку и размер мира. Не запускайте несколько областей одновременно.`,'Начать',confirm=>run('Запуск Chunky…','generate',{dim,radius,confirm}),false,'YES '+radius);
    }
    case 'firewall':return ask('Правило Radmin VPN','Windows запросит права администратора и откроет FIREWALL_RADMIN.bat. Скрипт проверит Java и адаптер Radmin VPN, затем настроит правило TCP 25565.','Запустить скрипт',()=>run('Открытие окна Windows…','firewall',{confirm:'RADMIN'}));
    case 'update':return ask('Обновить серверные моды?','Скрипт проверит текущие версии, создаст копию и проверит новые файлы. Сверьте версии Fabric API и Distant Horizons у игроков.','Проверить и обновить',confirm=>run('Обновление модов…','update',{confirm},true),false,'YES');
    case 'check':case 'diagnostics':{
      task=a==='check'?'Проверка обновлений…':'Диагностика сервера…';rules();
      try{
        const result=await request(a);
        if(a==='check')lastCheck=result;else lastDiagnosis=result;
        const el=$(a==='check'?'#changes':'#diagnosis');
        if(el){el.textContent=result;el.hidden=false;el.scrollIntoView({block:'nearest'})}
        else summary(a==='check'?'Проверка обновлений':'Диагностика',result);
      }finally{task='';rules()}
      break;
    }
  }
}
