'use strict';
let activeId='',recipient='',pool=[],libraryFlight=null,serverPickerBusy=false;
const startupTheme=localStorage.getItem('craft.theme')||'dark';
document.documentElement.dataset.theme=startupTheme;
window.language=localStorage.getItem('craft.lang')||'ru';
Object.assign(paths,{sun:'M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0 M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1 1m12 12 1 1M5 19l1-1M18 6l1-1',moon:'M20 14A9 9 0 1 1 10 3a7 7 0 0 0 10 11z',gift:'M3 8h18v4H3z M5 12v9h14v-9 M12 8v13 M12 8Q3 7 7 3q4-1 5 5q2-6 5-5 4 4-5 5'});
pages.items[1]='gift';
function shell(){
  const lib=!st||page==='library'||page==='wizard';
  document.body.classList.toggle('browse',lib);
  const theme=document.documentElement.dataset.theme;
  $('#toolbar').innerHTML=(!lib?openBtn():'')+
    (page!=='wizard'?mini('refresh','Обновить данные','refresh','id="refreshIcon"'):'')+
    mini('theme',theme==='dark'?'Светлая тема':'Тёмная тема',theme==='dark'?'sun':'moon')+
    btn('language',window.language==='ru'?'EN':'RU','','ico lang','', 'aria-label="Русский / English"');
  $('#switcher').innerHTML=lib?'':`<button data-page="library" class="selectedServer" aria-label="Мои серверы" title="${esc(st.title)}">${icon('server',19)}<span><strong>${esc(st.title)}</strong><small>${esc(st.core+' '+st.version)}</small></span>${icon('chevron',15)}</button>`;
  $('#nav').innerHTML=navMarkup();
  if(lib){
    $('#nav').innerHTML+=`<button data-page="wizard" aria-current="${page==='wizard'?'page':'false'}">${icon('plus',19)}<span>Создать сервер</span></button><button data-act="packShelf">${icon('box',19)}<span>Модпаки</span></button><button data-act="themeShelf">${icon('layers',19)}<span>Готовые серверы</span></button><button data-act="importServer">${icon('folder',19)}<span>Подключить</span></button><div id="recent"></div>`;
    $('#connection').innerHTML=`<div class="connect">${icon('shield')}<div><strong>Локальная панель</strong><span>Windows · x64</span></div></div>`;
    recent();if(page==='wizard')highlightWay(previousShelf||hubSection);
  }
  $('#nav').insertAdjacentHTML('beforeend',window.updateNavigation?.()||'');
}
function recent(){
  if(!$('#recent'))return;
  replace($('#recent'),pool.length?'<small>Библиотека</small>'+pool.map(s=>`<button data-act="selectServer" data-id="${s.id}" title="${esc(s.name)}" ${s.present?'':'disabled'}><i class="dot ${s.running?'green':''}"></i><span>${esc(s.name)}</span></button>`).join(''):'');
}
async function libraryPage(which){
  if(task)return;
  page=which;activeId='';st=cat=schema=null;recipient='';editMode='';editGroup='';
  lastCheck=lastDiagnosis='';fileLines=[];historyCmd.length=0;historyPos=0;
  $('#notice').textContent='';$('#content').scrollTo(0,0);
  document.body.classList.remove('menuOpen');
  $('h1').textContent=pages[page][0];
  const box=$('#page');box.className=page;box.innerHTML='';shell();
  if(['updates','about'].includes(which)){window.renderAppSettings();return}
  if(which==='wizard'){startHub(box);return}
  box.innerHTML=`<section class="hero welcome"><canvas id="sky" aria-hidden="true"></canvas><div class="scrim"></div>
    <div class="heroText"><div class="eyebrow">${icon('box',17)} CRAFTPANEL <span>/</span> JAVA EDITION</div>
    <h2>Библиотека серверов</h2><p>Создайте новый мир или подключите готовый сервер.</p>
    <div class="row wrap">${btn('createServer','Создать сервер','plus','primary')+btn('importServer','Подключить папку','folder','glass')}</div></div></section>
    <div class="shelfTitle"><h2>На этом компьютере <span id="poolSize"></span></h2>
    <div class="row wrap up-search">${window.checkGroupButton?.()||''}<label class="search">${icon('search',16)}<input type="search" id="poolQuery" aria-label="Поиск серверов" placeholder="Название или версия"></label></div></div>
    <div id="libraryCards"><div class="splash"><i class="spinner"></i></div></div>`;
  drawLandscape($('#sky'));
  $('#poolQuery').oninput=paintLibrary;
  await loadLibrary();
}
function loadLibrary(){
  if(libraryFlight)return libraryFlight;
  return libraryFlight=request('library').then(r=>{pool=r.entries;recent();paintLibrary()}).catch(e=>{if($('#libraryCards'))$('#libraryCards').textContent=e.message;toast(e.message,true)}).finally(()=>libraryFlight=null);
}
function paintLibrary(){
  const list=$('#libraryCards');if(!list)return;
  const q=$('#poolQuery').value.toLowerCase().trim();
  $('#poolSize').textContent=pool.length;
  const shown=pool.filter(x=>[x.name,x.core,x.version].join(' ').toLowerCase().includes(q));
  const html=shown.map(s=>`<article class="card libraryCard" data-sid="${s.id}">
  <div class="scene"><canvas aria-hidden="true"></canvas><span class="pill ${s.running?'on':''}"><i class="dot"></i>${!s.present?'Папка не найдена':s.running?'В сети':'Остановлен'}</span></div>
  <div class="tileinfo"><h2 title="${esc(s.name)}">${esc(s.name)}</h2><span>${esc(s.core)} · ${esc(s.version)} <b>·</b> ${isUdpCore(s.core)?'UDP':'TCP'} ${s.port}</span>${window.updateBadge?.(s)||''}</div>
  <div class="tileactions">${btn('selectServer','Управление','arrow','soft','',`data-id="${s.id}" ${s.present?'':'disabled'}`)}
  ${mini('forget','Убрать из списка','close',`data-id="${s.id}" ${s.running?'disabled':''}`)}</div></article>`).join('');
  replace(list,html||(pool.length?empty('Совпадений нет','search'):`<div class="firstSteps">${icon('server',26)}<div><strong>Здесь появятся ваши серверы</strong><p>При подключении папки миры и файлы останутся на месте.</p></div></div>`));
  for(const canvas of $$('#libraryCards canvas:not([width])')){
    const card=canvas.closest('[data-sid]'),entry=pool.find(s=>s.id===card.dataset.sid);
    const index=({Fabric:3,Paper:5,Purpur:6,Spigot:7,Forge:11,NeoForge:10,Quilt:2})[entry.core]||1;
    window.drawTerrain(canvas,index);
  }
}
async function openServer(id){
  if(task||serverPickerBusy)return;
  serverPickerBusy=true;
  try {
    if(inFlight)await inFlight;
    activeId=id;page='home';st=cat=schema=null;
    selected=localStorage.getItem('craft.mode.'+id)||'PERFORMANCE';
    if(!Object.hasOwn(modes,selected))selected='PERFORMANCE';
    $('#page').innerHTML='<div class="splash"><i class="spinner"></i>Загрузка сервера…</div>';
    document.body.classList.remove('menuOpen');
    historyCmd.length=0;historyPos=0;lastCheck=lastDiagnosis='';fileLines=[];editGroup='';editMode='';
    cat=await request('catalog');schema=await request('schema');st=await request('state');
    shell();renderPage();updateStatus();$('#content').scrollTo(0,0);
  }catch(e){await libraryPage('library');toast(e.message,true)}
  finally{serverPickerBusy=false}
}
function linkedServer(s){return {path:s.path,name:s.name,version:s.version,core:s.core,jar:s.jar,heap:s.heap}}
window.registerCreated=async result=>{
  const server=await request('attach',linkedServer(result));
  if($('#dialog').open)$('#dialog').close();
  await openServer(server.id);
  if(result.connection==='playit'&&st)go('network');
};
async function importServer(path=''){
  path=path||await request('pickExisting');if(!path)return;
  const already=pool.find(s=>s.path.toLowerCase()===path.toLowerCase());
  if(already)return openServer(already.id);
  modal('Подключение сервера','<div class="row"><i class="spinner"></i>Чтение файлов…</div>');
  const {server:s,inventory:i}=await request('inspect',{path}).catch(e=>{$('#dialog').close();throw e});
  if(!$('#dialog').open)return;
  const cores=coreNames;
  const disabled=s.legacy?'disabled':'';
  modal('Подключение сервера',`<p class="filepath">${esc(path)}</p>
    <label class="stack">Название<input id="importName" maxlength="80" value="${esc(s.name)}"></label>
    <div class="fields"><label class="stack">Версия Minecraft<input id="importVersion" ${disabled} value="${esc(s.version)}" placeholder="26.4"></label>
    <label class="stack">Ядро<select id="importCore" ${disabled}>${options(Object.fromEntries(cores.map(c=>[c,c])),s.core)}</select></label>
    <label class="stack">Файл запуска<select id="importJar" ${disabled}>${s.argFile?'<option value="">win_args.txt</option>':''}${options(Object.fromEntries(s.jars.map(x=>[x,x])),s.jar)}</select></label>
    <label class="stack">Память, ГБ<input id="importHeap" type="number" min="1" max="128" ${disabled} value="${s.heap}"></label></div>
    <div class="facts">${facts([['Java',s.major||'—'],['Миры',i.worlds.length],['Моды',i.mods.length],['Плагины',i.plugins.length]])}</div>
    ${note(s.legacy?'Найден исходный сервер CraftPanel. Профили запуска и инструменты управления миром доступны.':'Запускайте только доверенные серверы. При старте Java выполняет код ядра, модов и плагинов.','warn')}<div id="importError"></div>`,
    btn('agree','Подключить','plus','primary'),async()=>{
      const b=$('[data-act=agree]');b.disabled=true;
      try{
        const data={path,name:$('#importName').value,core:$('#importCore').value,version:$('#importVersion').value.trim(),jar:$('#importJar').value,heap:Number($('#importHeap').value)};
        if(!data.name.trim()||!/^\d+\.\d+(\.\d+)?$/.test(data.version)||!Number.isInteger(data.heap)||data.heap<1||data.heap>128)throw Error('Проверьте название, версию и память.');
        await window.registerCreated(data);
      }catch(e){$('#importError').textContent=e.message;b.disabled=false}
    });
}
function getJava(){
  ask('Установить Java?',`Для этого сервера нужна Java ${st.major}. Менеджер загрузит Temurin в собственную папку. Системная Java останется без изменений.`,'Установить',()=>run('Установка Java…','javaInstall'));
}
function licenseDialog(){
  modal('Minecraft EULA',`<p>Для запуска сервера прочитайте условия Minecraft EULA.</p>${btn('readLicense','Открыть Minecraft EULA','link')}<label class="row"><input type="checkbox" id="accept">Я принимаю Minecraft EULA для этого сервера</label>`,
    btn('agree','Сохранить согласие','check','primary','','disabled'),async()=>{
      if(!$('#accept').checked)return;
      $('#dialog').close();await run('Сохранение…','acceptLicense');
    });
  $('#accept').onchange=e=>$('[data-act=agree]').disabled=!e.target.checked;
}
function renderManaged(box){
  if(page==='network'){
    const inv=cat.inventory;
    box.innerHTML='<div class="facts" id="systemInfo"></div>'+card('Подключение и запуск',`<div class="body">
    <p class="filepath">${esc(cat.location)}</p><div class="row wrap">${btn('diagnostics','Запустить диагностику','pulse','primary','free')+(st.major?btn('heap','Выделить память','chip','soft','off'):'')+(!st.canStart&&st.major?btn('getJava','Установить Java','download','soft','off'):'')}</div><pre class="report" id="diagnosis" ${lastDiagnosis?'':'hidden'}>${esc(lastDiagnosis)}</pre></div>`)+
    card('Файлы сервера',`<div class="body">${[['Моды',inv.mods],['Плагины',inv.plugins],['Конфигурации',inv.configs]].map(([label,arr])=>`<details><summary>${label} · ${arr.length}</summary><pre class="report">${esc(arr.join('\n'))}</pre></details>`).join('')}</div>`,openBtn());
  }else{
    box.innerHTML='<div id="worldInfo" class="facts"></div>'+card('Миры',`<div class="body"><p>Выберите существующий мир для следующего запуска. Предыдущее значение level-name сохранится в копии настроек.</p></div>`+
      (cat.inventory.worlds.map(w=>`<div class="item"><div class="metricIcon mint">${icon('globe')}</div><strong class="grow">${esc(w)}</strong>${w===st.level?'<span class="tag">Активный</span>':btn('switchWorld','Выбрать','check','soft','off',`data-name="${esc(w)}"`)}</div>`).join('')||empty('Мир появится после первого запуска','globe')),btn('worldImport','Импорт мира','upload','soft','off')+openBtn());
  }
  updateManagedDetails();
}
function updateManagedDetails(){
  if(page==='world')replace($('#worldInfo'),facts([['Мир',st.level],['Режим',translate(st.props.gamemode)],['Хардкор',st.props.hardcore==='true'?'Включён':'Выключен'],['Свободно',gb(st.free)+' ГБ']]));
  if(page==='network')replace($('#systemInfo'),facts([['Состояние',statusText()],['Ядро',st.core],['Java',st.major],['Сеть',st.address]]));
}
async function desktopAction(a,b){
  switch(a){
    case 'language':{
      const flip=()=>{localStorage.setItem('craft.lang',window.language==='ru'?'en':'ru');if(st&&activeId)sessionStorage.setItem('craft.resume',JSON.stringify({id:activeId,page}));location.reload()};
      if(isDirty()||page==='wizard'||page==='items')ask('Сменить язык?','Поля с несохранёнными изменениями будут сброшены.','Продолжить',flip);else flip();
      break;
    }
    case 'theme':{
      const theme=document.documentElement.dataset.theme==='dark'?'light':'dark';
      document.documentElement.dataset.theme=theme;localStorage.setItem('craft.theme',theme);shell();if(st)updateStatus();break;
    }
    case 'createServer':go('wizard');break;
    case 'importServer':await importServer();break;
    case 'selectServer':await openServer(b.dataset.id);break;
    case 'forget':ask('Убрать сервер из списка?','Сервер, миры и все файлы останутся на диске.','Убрать',async()=>{try{await request('detach',{sid:b.dataset.id,confirm:b.dataset.id});await loadLibrary()}catch(e){toast(e.message,true)}});break;
    case 'readLicense':await request('eula');break;
    case 'getJava':getJava();break;
    case 'switchWorld':{
      const world=b.dataset.name;
      ask('Сменить мир?',world,'Выбрать',async()=>{if(await run('Смена мира…','switchWorld',{world,confirm:world}))renderPage()});break;
    }
    case 'heap':modal('Память Java',`<label class="stack">Лимит памяти, ГБ<input id="editHeap" type="number" value="${st.heap}" min="1" max="128" required></label>`,btn('agree','Сохранить','save','primary','off'),async()=>{
      if(!$('#editHeap').reportValidity())return;
      const heap=Number($('#editHeap').value);$('#dialog').close();
      if(await run('Сохранение…','setHeap',{heap}))renderPage();
    });break;
    default:return false;
  }
  return true;
}
