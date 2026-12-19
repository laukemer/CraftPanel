(()=>{
'use strict';
let meta, choice, data, screen, panelBox, preset, serial=0;
const dict=(en,ru)=>window.language==='en'?en:ru;
const a=(id,txt,iconName='',cl='')=>`<button type="button" class="${cl}" data-wz="${id}">${iconName?icon(iconName,17):''}${esc(txt)}</button>`;
const list=v=>Object.fromEntries(v.map(k=>[k,k]));
const steps=['Сценарий','Сервер','Мир и правила','Установка'];
const texts=[
['Custom setup','Choose a server and configure everything yourself.'],['Classic survival','Villages, dungeons and the default rules.'],['Vanilla+','Explore ruins and new settlements.'],['Optimized','Reduce tick and memory cost with server-side mods.'],['With friends','Eight slots, whitelist and no PvP. Add friends after startup.'],['SMP','Home points for players and a protected spawn.'],['RPG survival','Skills and abilities with AuraSkills.'],['Technical','Explore mechanics and test farms with Carpet.'],['SkyBlock','A floating island, a tree and a starter chest.'],['OneBlock','Mine the central block to get new resources.'],['Hardcore','Hard difficulty and a single life.'],['Modded survival','New structures, Carpet tools and Lithium.'],['Anarchy','PvP and an open spawn. Account checks stay enabled.'],['Creative','Build on a flat world with WorldEdit for operators.']
];
function setView(i,body,action){
  screen=i;
  panelBox.innerHTML=`<ol class="wz-steps">${steps.map((s,k)=>`<li class="${k===i?'now':k<i?'passed':''}"><b>${k<i?icon('check',15):k+1}</b><span>${s}</span></li>`).join('')}</ol>
    <div class="wz-pane">${body}</div><div id="wzError" role="alert"></div>${action?`<div class="wz-foot">${a('back','Назад')}${a('next',action,i===3?'download':'arrow','primary')}</div>`:''}`;
  $('#content').scrollTo(0,0);
}
function series(canvas,i){
  const g=canvas.getContext('2d');canvas.width=196;canvas.height=72;
  const colors=[['#355b99','#81e5d6','#233e63','#56cfaa'],['#5396b6','#ffd87e','#365240','#9cdb6e'],['#6260a0','#ecb386','#40315a','#bcb7fa'],['#163b57','#41aa9e','#153350','#76e2c3'],['#3687cd','#fde7ba','#315450','#80dc85'],['#705a8d','#fcbe84','#584363','#f4ac78'],['#582d75','#e59acc','#352253','#bc81d2'],['#314e68','#adab8d','#34374d','#c37959'],['#367dc6','#aae8f2','#375180','#73d675'],['#236d9b','#ffc88d','#583c41','#89d54f'],['#69203e','#fc7956','#3b2338','#ec6940'],['#383687','#ebc2ff','#372964','#8f9bdc'],['#6f363c','#f0b454','#552526','#ec8a49'],['#3186aa','#ffe0c4','#46627e','#faec97']][i];
  const [sky,haze,rock,grass]=colors;
  const fill=(x,y,w,h,c)=>{g.fillStyle=c;g.fillRect(Math.floor(x),Math.floor(y),w,h)};
  const gr=g.createLinearGradient(0,0,0,65);gr.addColorStop(0,sky);gr.addColorStop(1,haze);fill(0,0,196,72,gr);
  fill(124+Math.cos(i)*39,11+i%6,13,13,'#fff6ca');
  let seed=i+1;const r=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
  for(let n=0;n<11;n++){let x=r()*185,y=r()*33;fill(x,y,15,2,'#ffffff40');fill(x+3,y-2,7,2,'#ffffff3c')}
  function tree(x,y,w){fill(x-1,y-w,3,w,'#452e37');for(let j=0;j<4;j++){const half=Math.max(2,Math.floor(w*(.48-j*.085)));fill(x-half,y-w-j*w/4,half*2+1,5,grass);fill(x-half,y-w-j*w/4,half,5,'#18374066')}}
  if(i===8||i===9){const n=i===8?45:16;fill(100-n/2,36,n,14,rock);fill(100-n/2,36,n,4,grass);fill(100-n/3,50,n*.65,5,rock);if(i===8)tree(99,36,13);return}
  for(let j=0;j<3;j++)for(let x=0;x<196;x+=4){
    const y=43+j*10+Math.sin(x*.062+i*4+j)*7+Math.sin(x*.12)*3+r()*5;
    g.globalAlpha=[.35,.67,1][j];fill(x,y,4,72,rock);fill(x,y,4,2,grass);
    if(j===1&&r()<.21)tree(x,y,7+r()*8);
  }
  g.globalAlpha=1;
  if([0,5,6,7,11,13].includes(i))for(let k=0;k<4;k++){
    const x=35+k*12,y=21+r()*19;
    fill(x,y,12,60-y,rock);fill(x,y-2,12,3,grass);fill(x+4,y+4,3,6,'#ffe597');fill(x+9,y,3,60-y,'#0d132544');
  }else for(let j=0;j<4;j++)tree(18+r()*50,57+r()*5,10+r()*11);
}
window.drawTerrain=series;
function templates(){
  setView(0,`<div class="wz-gallery">${meta.templates.map((t,i)=>`<button type="button" class="wz-cover" data-wz="template" data-i="${i}">
    <canvas aria-hidden="true"></canvas><div class="wz-cardinfo"><strong>${esc(dict(texts[i][0],t.title))}</strong><p>${esc(dict(texts[i][1],t.desc))}</p>
    <span>${i?esc(t.core):meta.cores.length+' '+dict('engines','ядер')} · ${t.heap} ${dict('GB','ГБ')} · ${t.versions?esc(t.versions.join(', ')):t.core==='Vanilla'?'1.2.5+':'1.18.2+'}</span>
    <small>${esc([...(t.projects||[]),t.pack].filter(Boolean).join(' + ')||dict('No add-ons','Без дополнений'))}</small></div></button>`).join('')}</div>`);
  $$('.wz-cover canvas').forEach(series);
}
const field=(key,label,type='text',extra='')=>`<label class="stack">${label}<input type="${type}" name="${key}" value="${esc(data[key])}" ${extra}></label>`;
const number=(key,label,lo,hi)=>field(key,label,'number',`required min="${lo}" max="${hi}"`);
const select=(key,label,entries,fixed=false)=>`<label class="stack">${label}<select name="${key}" ${fixed?'disabled':''}>${options(entries,data[key])}</select></label>`;
const toggle=(key,label,fixed=false)=>`<label class="field toggle"><span>${label}</span><input type="checkbox" name="${key}" ${data[key]?'checked':''} ${fixed?'disabled':''}></label>`;
function choose(index){
  choice=meta.templates.find(t=>t.id===preset?.template)||meta.templates[index];
  const t=choice,versions=t.versions||meta.versions;
  chosenVersion=false;
  const prior=localStorage.getItem(engineMemory(t.core));
  data={template:t.id,path:'',name:dict(texts[index][0],t.title),core:t.core,version:versions.includes(prior)?prior:versions[0],heap:t.heap,players:t.players||20,game:t.mode||'survival',diff:t.difficulty||'normal',hardcore:!!t.hardcore,spawn:t.spawn??16,seed:'',world:t.world||'normal',view:12,sim:t.sim||8,structures:!t.pack,flight:false,forceMode:false,pvp:t.pvp??true,whitelist:!!t.whitelist,localOnly:true,hidden:false,installJava:false,allowBeta:false,idle:0,opLevel:4,port:25565,motd:'',contact:'',eula:false};
  Object.assign(data,{minHeap:1,cpu:0,gc:'auto',jarPath:'',connection:'local'},typeof preset==='object'&&preset?preset:{});
  if(data.pack?.path)data.packPath=data.pack.path;
  if(data.theme&&data.theme.id?.startsWith('game-'))Object.assign(data,{world:'flat',spawn:0,structures:false,forceMode:true});
  serverForm();
}
const engineMemory=id=>'craft.wizard.game.'+id;
const paperContact=id=>['Paper','Folia','Velocity'].includes(id)&&preset!=='custom';
const loaderCore=id=>['Fabric','Quilt','Forge','NeoForge'].includes(id);
const lockedVersion=()=>!!(data.pack||data.theme||choice.pack);
let catalog=null,contactTimer,chosenVersion=false;
function serverForm(){
  const unlocked=!lockedVersion(),custom=preset==='custom',engineGrid=choice.id==='custom'&&typeof preset==='string';
  setView(1,card('Параметры сервера',`<form class="body wz-form">
    ${engineGrid?'<div id="enginePick"></div>':''}<div id="egSummary">${EngineUI.summary(data.core)}</div>
    ${custom?a('jar',data.jarPath||'Выбрать JAR','folder','wz-folder'):''}
    <div class="fields">${field('name','Название','text','required maxlength="60"')}<label class="stack">Папка сервера${a('folder',data.path||'Выберите пустую папку','folder','wz-folder')}</label></div>
    <div id="paperContact" hidden>${field('contact','Публичный контакт для PaperMC','text','maxlength="140" placeholder="https://…"')}<p>${dict('PaperMC requires a public URL or email in download requests.','Для запросов в PaperMC укажите публичный сайт или почту. Контакт не сохраняется.')}</p></div>
    <section class="eg-versions" aria-label="Minecraft">
      ${unlocked&&!custom?'<div id="egHistory"></div>':''}
      <div class="eg-tools" ${unlocked?'':'hidden'}>
        <label class="search">${icon('search',15)}<input id="egQuery" type="search" autocomplete="off" placeholder="${dict('Find a version','Поиск версии')}" aria-label="${dict('Find a version','Поиск версии')}"></label>
        ${a('latest',dict('Latest stable','Последняя стабильная'),'','soft')}
        ${a('builds',dict('Refresh list','Обновить список'),'refresh','soft')}
      </div>
      <div class="eg-selects">
        ${select('core','Ядро',list(meta.cores.filter(id=>!custom||!['Bedrock','PocketMine-MP'].includes(id))),!engineGrid)}
        ${select('version','Minecraft',list([data.version]),!unlocked)}
        ${custom?'':`<label class="stack"><span id="egBuildLabel">Сборка</span><select name="pickedBuild" required></select></label>`}
      </div>
      <div class="eg-meta">
        ${unlocked&&!custom?`<label class="eg-preview"><input type="checkbox" id="egExperimental" ${data.experimental?'checked':''}>${dict('Show experimental','Экспериментальные')}</label>`:''}
        <span id="egStatus" role="status"></span>
      </div>
      <div id="engineHelp"></div>
      ${unlocked?'':`<div class="eg-hint"><span>${data.pack?dict('The modpack defines the Minecraft version.','Версию Minecraft задаёт модпак.'):dict('This template requires this version. Detaching removes the generated content.','Версия привязана к шаблону. Если его отключить, мир и механики шаблона созданы не будут.')}</span>${data.pack?'':a('detachTheme',dict('Use custom configuration','Настроить без шаблона'),'','soft')}</div>`}
    </section>
    ${custom?note('Запускайте только доверенный файл. JAR получает права вашей учётной записи Windows.','warn'):''}
    <div class="fields">${number('heap','Оперативная память, ГБ',1,128)}${number('port','Порт сервера',1024,65535)}
    ${select('connection','Подключение',{local:'Только этот компьютер',lan:'LAN · все интерфейсы',playit:'Playit · настроить после установки',direct:'Прямое · ручной проброс'})}</div>
    <details><summary>Параметры запуска</summary><div class="fields">${number('minHeap','Начальная память, ГБ · 0 авто',0,128)}</div></details>
    <label class="stack" id="backends" hidden>Внутренние порты серверов через запятую<input name="targets" value="${esc(data.targets||'25566')}"></label><p>При выборе LAN или прямого подключения сервер будет слушать все сетевые интерфейсы. Проверка аккаунтов останется включённой.</p>
    <div class="wz-java">${icon('chip')}<span>Java будет подобрана по версии Minecraft и ядру. Перед установкой вы сможете проверить выбор.</span></div></form>`),'Проверить сборку');
  const changed=(id,exactGame)=>{
    const changed=id!==data.core;
    catalog=null;serial++;
    clearTimeout(contactTimer);
    data.core=id;$('[name=core]').value=id;
    $('#egSummary').innerHTML=EngineUI.summary(id);
    $('#paperContact').hidden=!paperContact(id);
    $('#backends').hidden=!isProxy(id);
    $('#egQuery').value='';
    if(!custom)$('#egBuildLabel').textContent=loaderCore(id)?dict('Loader','Загрузчик')+' '+id:dict('Build','Сборка');
    if(changed){
      $('[name=heap]').value=EngineUI.engine(id)[2];$('[name=port]').value=isUdpCore(id)?19132:25565;
      data.pickedBuild='';data.allowBeta=false;
      const saved=localStorage.getItem(engineMemory(id));
      data.version=saved|| (chosenVersion?data.version:'');
    }
    if(exactGame){
      data.version=exactGame;data.pickedBuild='';data.allowBeta=false;chosenVersion=true;
      if(!data.experimental)localStorage.setItem(engineMemory(id),exactGame);
    }
    refreshBuilds(false,!!exactGame);
  };
  EngineUI.historyPicker($('#egHistory'),{
    cores:engineGrid?meta.cores:[data.core],template:choice.id,contact:()=>$('[name=contact]').value.trim(),
    select:(id,game,preview,contact)=>{
      data.experimental=preview;$('#egExperimental').checked=preview;
      if(paperContact(id))$('[name=contact]').value=contact;
      if(engineGrid)EngineUI.draw(id,changed,custom);
      changed(id,game);
      $('#egHistory details>summary').focus();
    }
  });
  if(engineGrid)EngineUI.draw(data.core,changed,custom);
  $('[name=core]').onchange=e=>{
    const button=$('[data-engine="'+e.target.value+'"]');
    if(button)button.click();
    else{changed(e.target.value);EngineUI.draw(data.core,changed,custom)}
  };
  changed(data.core);
  $('[name=version]').onchange=e=>selectGame(e.target.value);
  const pick=$('[name=pickedBuild]');
  if(pick)pick.onchange=()=>{data.pickedBuild=pick.value;data.allowBeta=false};
  $('[name=contact]').oninput=()=>{
    ++serial;clearTimeout(contactTimer);
    data.contact=$('[name=contact]').value.trim();
    const el=$('[name=contact]');
    $('#egStatus').textContent=dict('Waiting for contact…','Ожидание контакта…');
    $('[data-wz=next]').disabled=true;
    contactTimer=setTimeout(()=>{if(el.isConnected&&paperContact(data.core))refreshBuilds()},650);
  };
  $('#egQuery').oninput=renderGames;
  if($('#egExperimental'))$('#egExperimental').onchange=e=>{
    data.experimental=e.target.checked;data.allowBeta=false;
    if(!data.experimental&&catalog?.experimental.includes(data.version)){data.version='';data.pickedBuild=''}
    refreshBuilds();
  };
}
function selectGame(version){
  if(!version)return;
  data.version=version;data.pickedBuild='';data.allowBeta=false;chosenVersion=true;
  if(!lockedVersion()&&!catalog?.experimental.includes(version))localStorage.setItem(engineMemory(data.core),version);
  refreshBuilds();
}
function renderGames(){
  if(!catalog)return;
  const game=$('[name=version]'),q=$('#egQuery').value.trim().toLowerCase();
  const matches=catalog.versions.filter(v=>!q||v.toLowerCase().includes(q));
  const options=matches.map(v=>{
    const pre=catalog.experimental.includes(v);
    return `<option value="${esc(v)}"${data.version===v?' selected':''}>${esc(v)}${pre?' · Beta':''}</option>`;
  });
  // Searching must never implicitly replace the selected game or its build.
  const hidden=!matches.includes(data.version);
  if(hidden)options.unshift('<option value="">'+(matches.length?dict('Select a version','Выберите версию'):dict('No results','Нет совпадений'))+'</option>');
  game.innerHTML=options.join('');
  game.disabled=lockedVersion()||!matches.length;
  $('[data-wz=next]').disabled=hidden||!catalog.ready;
}
async function refreshBuilds(force=false,exact=false){
  const pick=$('[name=pickedBuild]'),game=$('[name=version]'),latest=$('[data-wz=latest]'),next=$('[data-wz=next]');
  const status=$('#egStatus'),help=$('#engineHelp'),query=$('#egQuery');
  const sid=++serial,contact=$('[name=contact]').value.trim(),core=data.core;
  clearTimeout(contactTimer);
  const fixed=lockedVersion(),custom=preset==='custom';
  const pinned=data.pack&&(data.loaderBuild||data.pickedBuild);
  next.disabled=true;game.disabled=true;query.disabled=true;latest.disabled=true;
  if(pick){pick.disabled=true;pick.innerHTML='<option value="">'+dict('Checking…','Проверка…')+'</option>'}
  status.textContent=dict('Loading versions…','Загрузка версий…');
  help.innerHTML='';catalog=null;
  try{
    if(!custom&&['Magma','Waterfall'].includes(core))throw Error(dict('Custom JAR only. Go back and choose Custom engine.','Только собственный JAR. Вернитесь и выберите «Своё ядро».'));
    if(paperContact(core)&&!contact)throw Error(dict('Enter a public contact to load PaperMC builds.','Введите публичный контакт для получения сборок PaperMC.'));
    let reply;
    if(custom){
      if(force)meta=await request('wizardMeta',{force:true});
      reply={versions:meta.versions,latest:meta.versions[0],offline:meta.offline,experimental:[],builds:[]};
      reply.version=reply.versions.includes(data.version)?data.version:reply.latest;
    }else{
      reply=await request('wizardBuilds',{core,version:data.version,contact,template:choice.id,force,catalog:!fixed&&!exact,experimental:!!data.experimental});
    }
    if(!game.isConnected||sid!==serial)return;
    data.version=reply.version;
    const versions=fixed?[data.version]:reply.versions;
    const preview=reply.experimental||[];
    const stable=reply.builds.filter(x=>!x.beta);
    const builds=pinned?reply.builds.filter(x=>x.build===pinned):data.experimental||fixed?reply.builds:stable;
    const visible=versions.filter(v=>fixed||data.experimental||!preview.includes(v)||!reply.latest);
    catalog={versions:visible,experimental:preview,latest:reply.latest,ready:custom||!!builds.length};
    latest.disabled=!reply.latest||!visible.includes(reply.latest);
    query.disabled=fixed;
    if(pick){
      pick.innerHTML=builds.map(x=>`<option value="${esc(x.build)}">${esc(x.build)} · ${x.beta?'Beta':dict('Stable','Стабильная')}</option>`).join('');
      if(builds.some(x=>x.build===data.pickedBuild))pick.value=data.pickedBuild;
      pick.disabled=!!pinned||!builds.length;
      data.pickedBuild=pick.value;
      if(!builds.length)pick.innerHTML='<option value="">—</option>';
    }
    renderGames();
    const total=(count,en,singular,few,many)=>{
      const mod=count%10,slot=count%100;
      const label=slot>10&&slot<15?many:mod===1?singular:mod>=2&&mod<=4?few:many;
      return count+' '+dict(en+(count===1?'':'s'),label);
    };
    status.textContent=(reply.offline?dict('Cached · ','Из кеша · '):'')+total(visible.length,'version','версия','версии','версий')+(pick?' · '+total(builds.length,'build','сборка','сборки','сборок'):'');
    const warnings=[];
    if(!catalog.ready)warnings.push(pinned?dict('Required loader is not available.','Требуемый загрузчик недоступен.'):dict('Only preview builds are available. Enable experimental versions.','Для этой версии доступны только тестовые сборки. Включите «Экспериментальные».'));
    if(core==='Bedrock')warnings.push(dict('Choose LAN or a direct connection.','Выберите LAN или прямое подключение.'));
    if(/^1\.(?:[0-9]|1[0-7])(?:\.|$| )/.test(data.version))warnings.push(dict('Legacy version. Check compatibility and security before exposing it to the Internet.','Архивная версия. Перед открытием доступа проверьте безопасность и совместимость.'));
    if(reply.offline)warnings.push(dict('Source unavailable. A live check is required for installation.','Источник недоступен. Перед установкой потребуется проверка по сети.'));
    help.innerHTML=warnings.map(x=>note(x,'warn')).join('');
  }catch(e){
    if(game.isConnected&&sid===serial){
      status.textContent=dict('List unavailable','Список недоступен');
      help.innerHTML=note(e.message,'warn');
      if(pick)pick.innerHTML='<option value="">—</option>';
      game.innerHTML='<option value="">—</option>';
    }
  }
}
function gameForm(){
  setView(2,card('Правила игры',`<form class="body wz-form"><div class="fields">
    ${select('game','Игровой режим',{survival:'Выживание',creative:'Творческий',adventure:'Приключение',spectator:'Наблюдатель'})}
    ${select('diff','Сложность',{peaceful:'Мирная',easy:'Лёгкая',normal:'Нормальная',hard:'Сложная'})}
    ${select('world','Генерация',{normal:'Обычный',flat:'Суперплоский',large_biomes:'Крупные биомы',amplified:'Расширенный'},!!choice.pack)}
    ${field('seed','Сид мира','text','placeholder="Пустое поле — случайный сид" maxlength="128"')}
    ${number('players','Максимум игроков',1,500)}${number('spawn','Защита спавна, блоков',0,10000)}
    ${number('view','Дальность прорисовки',3,32)}${number('sim','Дальность симуляции',3,32)}
    ${toggle('hardcore','Хардкор')+toggle('pvp','PvP')+toggle('whitelist','Белый список')+toggle('structures','Генерировать структуры',!!choice.pack)}</div>
    <details><summary>Дополнительные параметры</summary><div class="fields">${field('motd','Описание сервера','text','maxlength="128"')+number('opLevel','Уровень оператора',1,4)+number('idle','Отключать за простой, мин · 0 выкл.',0,10080)+toggle('flight','Разрешить полёт')+toggle('hidden','Скрывать имена игроков')+toggle('forceMode','Задавать режим при входе')}</div></details></form>`),'Продолжить');
  const features=data.features||{};
  for(const key of ['game','world']){
    const field=$('[name='+key+']');
    for(const entry of [...field.options])if(features[entry.value]===false)entry.remove();
    if(!field.value)field.selectedIndex=0;
  }
  for(const key of ['sim','spawn','opLevel','idle','forceMode','hidden']){
    if(features[key==='sim'?'simulation':key]===false){
      const field=$('[name='+key+']');field.disabled=true;field.closest('label').hidden=true;
    }
  }
  if(features.maxView){
    const view=$('[name=view]');view.max=features.maxView;view.value=Math.min(features.maxView,+view.value);
  }
  if(choice.pack)$('[name=spawn]').disabled=true;
  const hard=()=>{const h=$('[name=hardcore]').checked;for(const key of ['game','diff']){const el=$('[name='+key+']');if(h)el.value=key==='game'?'survival':'hard';el.disabled=h}};
  $('[name=hardcore]').onchange=hard;hard();
  if(data.theme?.id?.startsWith('game-'))for(const key of ['hardcore','pvp','world','game','spawn','structures','forceMode','diff'])$('[name='+key+']').disabled=true;
}
function confirmForm(){
  const t=choice;
  setView(3,card('Проверка и установка',`<form class="body wz-form"><h2>${esc(data.name)}</h2><p class="filepath">${esc(data.path)}</p>
    <div class="facts">${facts([['Minecraft',data.version],[data.core,data.build],['Память',data.heap+' '+dict('GB','ГБ')],['Порт',data.port]])}</div>
    <p>${esc([data.core,...(t.projects||[]),t.pack].filter(Boolean).join(' + '))}</p>
    ${data.runtimes?.length?select('major','Совместимая версия Java',Object.fromEntries(data.runtimes.map(r=>[r.major,'Java '+r.major+' · '+(r.installed?dict('Installed','Установлена'):'Eclipse Temurin')]))):note('Для этого ядра Java не требуется.')}
    ${data.runtimes?.length?`<details><summary>Параметры Java</summary><div class="fields">${number('cpu','Потоки · 0 авто',0,128)+select('gc','Сборщик мусора',{auto:'Авто',g1:'G1',zgc:'ZGC'})}</div></details>`:''}
    <div id="javaInstall">${toggle('installJava','Скачать Java для этого сервера')}</div>${data.beta?toggle('allowBeta',data.jarPath?'Доверяю выбранному файлу':'Разрешить бета-версию ядра'):''}
    ${a('eula','Открыть Minecraft EULA','link','soft')}
    ${toggle('eula','Я принимаю Minecraft EULA для этого сервера')}
    </form>`),'Установить');
  const rt=$('[name=major]');
  if(rt)rt.value=String(data.major);
  const check=()=>{
    data.installed=!rt||!!data.runtimes.find(x=>x.major===+rt.value)?.installed;
    $('#javaInstall').hidden=data.installed;
    if(!rt){data.cpu=0;data.gc='auto';return}
    const cpu=$('[name=cpu]'),gc=$('[name=gc]');
    cpu.disabled=+rt.value<11;
    if(cpu.disabled)cpu.value='0';
    cpu.title=cpu.disabled?'Доступно с Java 11':'';
    const z=gc.querySelector('[value=zgc]');
    z.disabled=z.hidden=+rt.value<16;
    if(z.disabled&&gc.value==='zgc')gc.value='auto';
  };
  if(rt)rt.onchange=check;check();
}
function readForm(){
  const form=$('.wz-form');if(!form.reportValidity())return false;
  for(const el of form.querySelectorAll('[name]'))data[el.name]=el.type==='checkbox'?el.checked:el.type==='number'||el.name==='major'?Number(el.value):el.value;
  return true;
}
async function create(){
  if(!data.eula)throw Error(dict('Read and accept the EULA before installation.','Для установки примите Minecraft EULA.'));
  if(!data.installed&&!data.installJava)throw Error(dict('Allow the required Java download.','Разрешите загрузку нужной версии Java.'));
  data.job=crypto.randomUUID().replaceAll('-','');
  task='Установка сервера…';
  setView(3,`<section class="card wz-progress"><i class="spinner"></i><h2 id="wzLabel">Проверка настроек</h2><progress max="100" value="1"></progress>${a("cancel","Отменить","close")}<p>Дождитесь окончания установки. Окно можно свернуть.</p></section>`);
  let busy=false;
  const timer=setInterval(async()=>{
    if(busy)return;
    busy=true;
    try{const p=await request('wizardProgress',{job:data.job});if(p.label&&$('#wzLabel')){$('#wzLabel').textContent=p.label;$('.wz-progress progress').value=p.percent}}catch{}finally{busy=false}
  },1250);
  try{
    const installed=await request('wizardCreate',data);
    task='';await window.registerCreated(installed);if(data.connection==='playit'&&st)go('network');
    toast('Сервер создан');
  }catch(e){if(page==='wizard')confirmForm();throw e}
  finally{clearInterval(timer);task=''}
}
async function handle(e){
  const b=e.target.closest('[data-wz]');if(!b)return;
  if(b.dataset.wz==='cancel'){b.disabled=true;try{toast(await request('wizardCancel',{job:data.job}))}catch(e){toast(e.message,true)}return}
  if(task)return;
  const act=b.dataset.wz,orig=b.innerHTML;
  b.disabled=true;
  try{
    if(act==='retry')return window.renderWizard(panelBox,preset);
    if(act==='template')return choose(Number(b.dataset.i));
    if(act==='builds')return await refreshBuilds(true);
    if(act==='latest'&&catalog?.latest){$('#egQuery').value='';selectGame(catalog.latest);return}
    if(act==='detachTheme'){
      for(const field of $$('.wz-form [name]'))if(!field.disabled)data[field.name]=field.type==='number'?Number(field.value):field.value;
      choice=meta.templates.find(t=>t.id==='custom');
      preset='clean';
      Object.assign(data,{template:'custom',theme:null,world:'normal',spawn:16,structures:true,forceMode:false,pickedBuild:'',allowBeta:false});
      return serverForm();
    }
    if(act==='jar'){const file=await request('pickJar');if(file){data.jarPath=file;b.textContent=file}return}
    if(act==='folder'){
      const path=await request('pickNew');if(path){data.path=path;b.innerHTML=icon('folder')+esc(path)}return;
    }
    if(act==='eula')return await request('eula');
    if(act==='back'){if(screen===1){if(preset==='templates')templates();else wizardBack();}else if(screen===2)serverForm();else gameForm();return}
    if(act!=='next'||!readForm())return;
    if(screen===1){
      if(!data.path)throw Error(dict('Choose an empty directory.','Выберите пустую папку.'));
      b.innerHTML='<i class="spinner"></i>'+dict('Checking…','Проверка…');
      if(preset==='custom'&&!data.jarPath)throw Error('Выберите JAR.');
      if(data.minHeap>data.heap)throw Error('Начальная память выше максимума.');
      if(!catalog?.ready||!data.version)throw Error(dict('Wait for a compatible build.','Дождитесь проверки совместимой сборки.'));
      data.localOnly=['local','playit'].includes(data.connection);data.backends=isProxy(data.core)?data.targets.split(',').map(s=>s.trim()):[];
      if(data.core==='Bedrock'&&data.localOnly)throw Error('Bedrock Dedicated Server требует доступ по LAN или прямую привязку.');
      if(!data.jarPath&&['Magma','Waterfall'].includes(data.core))throw Error('Используйте «Своё ядро».');
      const pending=serial;
      const checked=await request('wizardCheck',{version:data.version,core:data.core,contact:data.contact,jarPath:data.jarPath,pickedBuild:data.loaderBuild||data.pickedBuild});
      if(page==='wizard'&&b.isConnected&&pending===serial){Object.assign(data,checked);gameForm()}
    }else if(screen===2){
      if(data.features?.simulation!==false&&data.sim>data.view)throw Error(dict('Simulation exceeds render distance.','Симуляция не должна превышать дальность прорисовки.'));
      confirmForm();
    }else await create();
  }catch(err){
    if($('#wzError')){$('#wzError').innerHTML=note(err.message,'warn');$('#wzError').scrollIntoView({block:'nearest'})}else toast(err.message,true);
  }finally{if(b.isConnected){b.disabled=(act==='next'&&screen===1&&(!catalog?.ready||!$('[name=version]')?.value))||(act==='latest'&&!catalog?.latest);if(act==='next')b.innerHTML=orig}}
}
window.renderWizard=async (box,setup='templates')=>{
  preset=setup;
  panelBox=box;box.innerHTML='<div class="splash"><i class="spinner"></i>Загрузка версий Minecraft…</div>';
  try{
    const sid=++serial;
    const refreshed=await request('wizardMeta');
    if(sid!==serial)return;
    meta=refreshed;
    if(page!=='wizard'||!box.isConnected)return;
    if(preset==='templates')templates();else choose(0);
  }catch(e){if(page==='wizard')box.innerHTML=note(e.message,'warn')+a('retry','Повторить','refresh')}
};
document.addEventListener('click',handle);
document.addEventListener('submit',e=>{if(e.target.matches('.wz-form'))$('[data-wz=next]')?.click()});
})();
