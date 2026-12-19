'use strict';
const $=s=>document.querySelector(s), $$=s=>[...document.querySelectorAll(s)];
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const num=(n,d=0)=>Number(n).toLocaleString('ru-RU',{maximumFractionDigits:d});
const gb=n=>num(n/1073741824,1);
const size=n=>n>=1073741824?gb(n)+' ГБ':n>=1048576?num(n/1048576,1)+' МБ':num(n/1024,1)+' КБ';
const clock=n=>[Math.floor(n/3600),Math.floor(n/60)%60,n%60].map(v=>String(v).padStart(2,'0')).join(':');
const markup=new WeakMap();
const replace=(el,html)=>{if(el && markup.get(el)!==html){el.innerHTML=html;markup.set(el,html)}};
const btn=(a,t,i='',cls='',rule='',extra='')=>`<button type="button" class="${cls}" data-act="${a}" ${rule?'data-rule="'+rule+'"':''} ${extra}>${i?icon(i,17):''}${esc(t)}</button>`;
const mini=(a,label,i,extra='')=>btn(a,'',i,'ico','',`title="${esc(label)}" aria-label="${esc(label)}" ${extra}`);
const options=(items,current)=>Object.entries(items).map(([v,t])=>`<option value="${esc(v)}" ${v===current?'selected':''}>${esc(t)}</option>`).join('');
const openBtn=(name='',title='Папка сервера')=>btn('open',title,'folder','soft','',`data-name="${name}"`);
const note=(text,kind='')=>`<div class="note ${kind}">${icon(kind==='warn'?'warning':'shield',17)}<span>${esc(text)}</span></div>`;
const card=(title,body,tools='',cls='')=>`<article class="card ${cls}"><div class="cardhead"><h2>${title}</h2>${tools}</div>${body}</article>`;
const modes={PERFORMANCE:'Performance',BALANCED:'Balanced',ULTRA_DISTANCE:'Ultra Distance',LOCAL:'Локальный',TUNED:'Панель',TUNED_LOCAL:'Панель · локально'};
const pages={
  migrate:['Версия и ядро','layers'],updates:['Обновления','download'],about:['О программе','shield'],
  library:['Мои серверы','server'],wizard:['Создать сервер','plus'],home:['Обзор','board'],console:['Консоль','console'],players:['Игроки','users'],items:['Предметы','box'],logs:['Журналы','file'],content:['Каталог','download'],
  settings:['Настройки','settings'],world:['Управление миром','globe'],seeds:['Каталог сидов','terrain'],copies:['Резервные копии','backup'],mods:['Моды','box'],network:['Сеть и подключение','tower'],files:['Файлы','folder'],automation:['Задачи','time']
};
const pending=new Map(),historyCmd=[];
let seq=0,st,cat,schema,page='library',inFlight,task='',toastTimer,historyPos=0,modalAction=null;
let selected=localStorage.getItem('craft.mode')||'PERFORMANCE';
if(!Object.hasOwn(modes,selected))selected='PERFORMANCE';
const bridge=window.chrome?.webview;
bridge?.addEventListener('message',e=>{
  const {id,response}=e.data, handler=pending.get(id);
  if(!handler)return;
  pending.delete(id);
  response.ok?handler.resolve(response.data):handler.reject(new Error(response.error||'Операция прервана.'));
});
function request(op,body={}){
  return new Promise((resolve,reject)=>{
    if(!bridge)return reject(new Error('Откройте CraftPanel.exe.'));
    const id=++seq; pending.set(id,{resolve,reject});bridge.postMessage({sid:activeId,...body,id,op});
  });
}
function toast(text,err=false) {
  const box=$('#toast');
  clearTimeout(toastTimer);
  box.hidden=false;box.className=err?'error':'';
  box.innerHTML=icon(err?'warning':'check')+`<span>${esc(text)}</span>`+mini('hideToast','Закрыть','close');
  toastTimer=setTimeout(()=>box.hidden=true,err?10500:4400);
}
function modal(title,body,buttons='',callback=null){
  const dlg=$('#dialog');
  modalAction=callback;
  dlg.innerHTML=`<div class="cardhead"><h2 id="modal-heading">${esc(title)}</h2>${mini('close','Закрыть','close')}</div><div class="modalbody">${body}</div><div class="modalfoot">${btn('close',buttons?'Отмена':'Закрыть')+buttons}</div>`;
  if(!dlg.open)dlg.showModal();
  dlg.querySelector('input,select')?.focus(); rules();
}
function ask(title,text,go,callback,hot=false,word=''){
  modal(title,`<p>${esc(text)}</p>`+(word?`<label class="stack">Для подтверждения введите <b>${esc(word)}</b><input autocomplete="off" id="proof"></label>`:''),
    btn('agree',go,'',hot?'danger':'primary','free',word?'disabled data-required="'+esc(word)+'"':''),async()=>{
      if(word && $('#proof').value!==word)return;
      $('#dialog').close();
      await callback(word);
    });
  if(word)$('#proof').oninput=e=>{$('[data-act="agree"]').disabled=!!task||e.target.value!==word};
}
function summary(title,result){ modal(title,`<pre class="report">${esc(result)}</pre>`); }
function rules(){
  if(!st)return;
  const valid={free:true,ready:st.ready&&st.managed,active:st.running&&st.managed,off:!st.running&&!st.busy,
    launch:!st.running&&!st.pending&&!st.busy,backup:!st.running&&!st.busy};
  $$('[data-rule]').forEach(b=>{
    const rule=b.dataset.rule,blocked=!!task||!valid[rule];
    b.disabled=blocked||!!(b.dataset.required && $('#proof')?.value!==b.dataset.required);
    b.title=blocked?(task||({ready:'Нужен запущенный сервер',active:'Нет активного диспетчера',off:'Сначала остановите сервер',backup:'Сначала остановите сервер',launch:'Сервер занят или обслуживание не завершено'})[rule]||''):'';
  });
  const taskBox=$('#task');taskBox.hidden=!task;
  if(task)replace(taskBox,'<i class="spinner"></i>'+esc(task));
}
async function run(title,op,data={},report=false){
  if(task)return;
  task=title;rules();
  try{
    const result=await request(op,data);
    if(op.startsWith('vault')||op==='worldImport'||['backup','restore','update','reset','start','stop','restart','diagnostics'].includes(op))cat=await request('catalog');
    if(inFlight)await inFlight;
    await poll();
    if((op.startsWith('vault')||op==='worldImport'||['settings','profile','backup','restore','update','reset'].includes(op)) && ['copies','settings','mods','world'].includes(page))renderPage();
    if(report || result?.length>130)summary(title.replace(/…$/,''),result);
    else toast(result||'Готово');
    return true;
  }catch(e){ if(e.message.length>130)summary('Операция прервана',e.message);else toast(e.message,true);return false;}
  finally{task='';rules();if(page==='home')updateHome()}
}
function send(text){
  if(/^\/?(minecraft:)?stop\s*$/i.test(text.trim()))return power('stop');
  if(/^\/?(minecraft:)?op\s+/i.test(text.trim()))return ask('Выдать права оператора?',operatorWarning(),'Выдать права',()=>command(text),true);
  return command(text);
}
function command(text){return run('Отправка команды…','command',{text,session:st.session})}
function operatorWarning(){return st.props['online-mode']==='false'?'Проверка аккаунтов отключена. Человек с чужим ником сможет получить права оператора. Продолжить?':'Игрок получит доступ к административным командам сервера.'}
function power(op){
  if(op==='start'&&!st.eula&&!st.legacy)return licenseDialog();
  if(op==='start'&&!st.canStart&&!st.legacy)return getJava();
  if(op==='start')return run('Запуск сервера…','start',{mode:selected==='LOCAL'?'BALANCED':selected==='TUNED_LOCAL'?'TUNED':selected,local:['LOCAL','TUNED_LOCAL'].includes(selected)});
  const restart=op==='restart',confirm=st.session;
  const impact=st.count==null?serverText('Игроков в сети — неизвестно. Сервер сохранит мир и отключит игроков.','Player count unknown. The server will save and disconnect all players.'):
    `Игроков в сети — ${st.count}. Сервер сохранит мир и отключит игроков.`;
  ask(restart?'Перезапустить сервер?':'Остановить сервер?',impact+(restart?serverText(' Затем он запустится с текущим профилем.',' It will restart with the current profile.'):''),
    restart?'Перезапустить':'Сохранить и остановить',()=>run(restart?'Сохранение и перезапуск…':'Сохранение мира и остановка…',op,{confirm}),!restart);
}
function navMarkup(){
  return Object.entries(pages).filter(([k])=>!['wizard','updates','about'].includes(k)&&(k!=='migrate'||isProxy(st?.core)||isUdpCore(st?.core))&&(st||k==='library')&&(k!=='mods'||st.legacy)&&(!(isProxy(st?.core)||isUdpCore(st?.core))||!['players','items','world','seeds','settings','content'].includes(k))).map(([k,[text,i]])=>(k==='home'?'<small>Сервер</small>':k==='settings'?'<small>Управление</small>':'')+
    `<button type="button" data-page="${k}" title="${text}" aria-label="${text}" aria-current="${k===page?'page':'false'}">${icon(i,19)}<span>${k==='world'?'Мир':k==='network'?'Сеть':text}</span>${k==='players'?'<b id="navcount">0</b>':''}</button>`).join('');
}
function statusText(){return st.ready?'В сети':st.running?(st.managed?'Запускается':'Нет связи'):st.busy?'Обслуживание':'Остановлен'}
function updateStatus(){
  const local=st.address.startsWith('127.')||(!st.running&&['LOCAL','TUNED_LOCAL'].includes(selected));
  if($('#navcount'))$('#navcount').textContent=st.count??'—';
  replace($('#connection'),`<div class="connect">${icon(local?'server':'tower',19)}<div><strong>${st.legacy?(local?'Этот компьютер':'Radmin VPN'):esc(st.core)}</strong><span>${st.legacy?(local?'Локальный режим':'Частная сеть'):'Minecraft '+esc(st.version)}</span></div><i class="dot ${local?'':'green'}"></i></div>`);
  replace($('#notice'),st.message?note(st.message,'warn'):'');
  trackSample();
  if(page==='home')updateHome();
  if(page==='items')window.updateItems?.();
  if(page==='console')updateConsole();
  if(page==='players')updatePlayers();
  if(page==='network'||page==='world'){if(st.legacy)updateDetails();else updateManagedDetails()}
  rules();
}
function poll(){
  if(serverPickerBusy||!activeId||page==='library'||page==='wizard')return Promise.resolve();
  const previous=activeId;
  if(inFlight)return inFlight;
  inFlight=request('state').then(data=>{
    if(previous!==activeId||page==='library'||page==='wizard')return;
    st=data;
    if(st.running && Object.hasOwn(modes,st.mode))selected=st.address.startsWith('127.')?({BALANCED:'LOCAL',TUNED:'TUNED_LOCAL'}[st.mode]||st.mode):st.mode;

    updateStatus();
  }).catch(e=>{replace($('#notice'),note(e.message,'warn'))}).finally(()=>inFlight=null);
  return inFlight;
}
async function refresh(){
  if(page==='library')return loadLibrary();
  if(['updates','about'].includes(page))return window.refreshUpdates();
  if(page==='wizard'||!activeId)return;
  $('#refreshIcon')?.classList.add('spin');
  try{
    cat=await request('catalog');
    if(!schema)schema=await request('schema');
    await poll();
    if(st && !['home','console','players'].includes(page))renderPage();
  }catch(e){toast(e.message,true)}
  finally{$('#refreshIcon')?.classList.remove('spin')}
}
function go(k){
  if(!Object.hasOwn(pages,k)||(!st&&!['library','wizard','about','updates'].includes(k)))return;
  if(task)return toast(task);
  document.body.classList.remove('menuOpen');
  if($('#dialog').open)$('#dialog').close();
  guardEdits(()=>navigate(k));
}
function navigate(k){
  if(k==='settings'&&page!=='settings')editGroup='';
  if(k==='library'||k==='wizard'||(!st&&['updates','about'].includes(k)))return libraryPage(k);
  page=k;renderPage();updateStatus();$('#content').scrollTo(0,0);
  $('#content').focus({preventScroll:true});
  if(k==='console' && st.ready)$('#cmd')?.focus();
  if(['copies','logs','mods'].includes(k)){const id=activeId;request('catalog').then(c=>{if(id!==activeId||page!==k)return;cat=c;if(k!=='logs'&&!isDirty()&&!backupSelection().length&&!$('#dialog').open)renderPage()}).catch(e=>toast(e.message,true))}
}
function renderPage(){
  if(!st)return;
  $('h1').textContent=pages[page][0];
  $$('[data-page]').forEach(el=>el.setAttribute('aria-current',el.dataset.page===page?'page':'false'));
  const box=$('#page');box.className=page;
  if(page==='home'){
    box.innerHTML=`<section class="hero"><canvas id="sky" aria-hidden="true"></canvas><div class="scrim"></div>
      <div class="heroText"><div class="serverName"><h2 id="title"></h2><span id="status"></span></div>
      <div class="meta"><span>Minecraft ${esc(st.version)}</span><i></i><span>${esc(st.core)}</span><i></i><span id="hard"></span></div>
      <button class="address" data-act="address" title="Скопировать адрес"></button>
      <div id="power" class="row"></div></div></section>
      <section id="metrics"></section>
      <div class="overviewGrid">${consoleCard(true)}${card('Игроки','<div id="roster"></div><div class="rosterEnd">'+btn('players','Управление игроками','arrow','text')+'</div>',mini('players','Открыть список','right'),'rosterCard')}</div>`;
    drawLandscape($('#sky'));updateHome();
  } else if (page==='items'){window.renderItems(box,recipient);recipient=''}
  else if(page==='migrate')window.renderMigration();
  else if(['updates','about'].includes(page))window.renderAppSettings();
  else if (page==='seeds')window.renderSeeds(box);
  else if (page==='content')window.renderContent(box);
  else if(page==='network')window.renderNetwork(box);
  else if(page==='files')renderFiles(box);
  else if(page==='automation')renderAutomation(box);
  else if(!st.legacy&&page==='world')renderManaged(box);
  else renderExtra(box);
  rules();
}
function metric(title,value,hint,i,c){
  return `<article class="metric"><div class="metricIcon ${c}">${icon(i,21)}</div><div><span>${title}</span><strong>${value} <em>${hint}</em></strong></div></article>`;
}
function updateHome(){
  const launchModes=modeChoices(st);
  if(!Object.hasOwn(launchModes,selected))selected=selected==='TUNED_LOCAL'?'LOCAL':'PERFORMANCE';
  const p=st.props,profile=st.legacy?(selected.startsWith('TUNED')?st.tuning.values:st.profiles[selected==='LOCAL'?'BALANCED':selected]):{Heap:st.heap,View:Number(p['view-distance'])};
  const title=st.title||p.motd?.split('|')[0].replace(/\u00a7[a-z0-9]/gi,'').trim()||'Minecraft';
  $('#title').textContent=title;$('#title').title=title;
  replace($('#status'),`<span class="pill ${st.ready?'on':st.running||st.busy?'wait':''}"><i class="dot"></i>${statusText()}</span>`);
  const special=isProxy(st.core)||isUdpCore(st.core);
  $('.rosterCard').hidden=special;$('.overviewGrid').classList.toggle('cp-wide',special);
  replace($('#hard'),special?(isProxy(st.core)?'Прокси':'Bedrock'):p.hardcore==='true'?icon('heart',14)+'Хардкор':esc(translate(p.gamemode)));
  const addr=st.legacy&&['LOCAL','TUNED_LOCAL'].includes(selected)&&!st.running?'127.0.0.1:'+st.address.split(':').pop():st.address;
  const address=$('.address');address.dataset.text=addr;
  replace(address,icon('link',15)+esc(addr)+icon('copy',14));
  const modeKey=(st.running?st.session:'off'+st.canStart+st.eula)+st.tuning?.name+st.heap+st.major;
  if($('#power').dataset.key!==modeKey){
    $('#power').dataset.key=modeKey;
    $('#power').innerHTML=st.running?
      btn('stop','Остановить','stop','danger','active')+btn('restart','Перезапустить','refresh','glass','ready'):
      btn('start',!st.canStart&&!st.legacy?'Установить Java':'Запустить','play','primary','launch')+(!st.legacy?(st.major?btn('heap',st.heap+' ГБ · Java '+st.major,'chip','glass','off'):''):`<label class="mode">${icon('bolt',16)}<select id="mode" data-rule="launch" aria-label="Профиль запуска">${options(launchModes,selected)}</select>${icon('chevron',16)}</label>`);
  }
  if(st.running&&!$('.cp-charts'))renderCharts($('#page'));
  if(!st.running)$('.cp-charts')?.remove();
  if(st.canTune&&!$('#power [data-act="performance"]'))$('#power').insertAdjacentHTML('beforeend',btn('performance',st.legacy?'Режимы':modeTitle(st.tuning?.name)||'Режимы','bolt','glass','free'));
  if(st.canUpdate&&!$('#power [data-act="engine"]'))$('#power').insertAdjacentHTML('beforeend',btn('engine','Ядро','layers','glass','off'));
  const online=st.count==null?serverText('Неизвестно','Unknown'):'/ '+st.max;
  replace($('#metrics'),metric('Игроки онлайн',special?'—':st.count??'',special?'':online,'users','mint')+
    (st.running?metric(st.major?'Память Java':'Память',gb(st.ram),'ГБ','chip','blue'):metric('Лимит памяти',Number(profile.Heap),'ГБ','chip','blue'))+
    (st.running?metric('Нагрузка CPU',st.cpu===null?'—':num(st.cpu,1),'%','pulse','amber'):metric('Дальность',Number(profile.View)||'—',profile.View?'чанк'+plural(profile.View):'','layers','amber'))+
    (st.running?metric('Время работы',clock(st.uptime),'','time','peach'):metric('Свободно',gb(st.free),'ГБ','disk','peach')));
  updateConsole();
  const names=allNames().slice(0,4);
  replace($('#roster'),names.length?names.map(n=>playerRow(n,true)).join(''):empty('Список появится после первого входа','users'));
}
function plural(n){return n%10===1 && n%100!==11?'':n%10>=2 && n%10<=4 && !(n%100>=12&&n%100<=14)?'а':'ов'}
function empty(msg,i){return `<div class="empty">${icon(i,25)}${esc(msg)}</div>`}


function consoleCard(small=false){
  const tools=small?mini('console','Развернуть консоль','expand'):isProxy(st.core)||isUdpCore(st.core)?'':`<div class="row wrap">${btn('stats','TPS и нагрузка','pulse','soft','ready')}${btn('save','Сохранить мир','save','soft','ready')}</div>`;
  return card('Консоль'+(small?'':` <span id="conStatus"></span>`),
    (!small?`<div class="filters">${filterBar()}${btn('bottom','В конец','chevron','soft')}</div>`:'')+
    `<div class="terminal" role="region" aria-label="Вывод сервера" tabindex="0"></div>
      <form class="cmd" id="commandForm"><span>›</span><input aria-label="Команда Minecraft" autocomplete="off" spellcheck="false" maxlength="2048" id="cmd" data-rule="ready"><button data-rule="ready" aria-label="Отправить команду">${icon('send',17)}</button></form>`,tools,'terminalCard'+(small?' compact':''));
}
function filterBar(){
  return `<label class="search">${icon('search',16)}<input type="search" placeholder="Поиск по журналу" id="filter" aria-label="Поиск по журналу"></label><select aria-label="Тип записи" id="level">${options({all:'Все записи',warn:'Предупреждения',error:'Ошибки',chat:'Чат и игроки',chunky:'Chunky'},'all')}</select>`;
}
function logParts(raw){
  const rx=/^\[([\d:]+)\] \[(.+?)\/(\w+)\]: (.*)$/;
  const match=raw.match(rx);
  const [,time,,level,line]=match||['','','','',raw];
  const type=['ERROR','FATAL'].includes(level)?'error':level==='WARN'?'warn':/(\[Chunky\]|Chunky >)/i.test(line)?'chunky':/joined the game|left the game|logged in|<\w+> /.test(line)?'chat':'info';
  return {time,level,line:line.replace(/^System chat: /,''),type};
}
function writeLog(lines,force=false){
  const el=$('.terminal'); if(!el)return;
  const filter=$('#filter')?.value.toLowerCase()||'', level=$('#level')?.value||'all';
  const compact=page==='home', rows=compact?lines.slice(-24):lines;
  const key=[rows.length,rows[0],rows.at(-1),filter,level].join('\n');
  if(!force && el.logKey===key)return;
  const follow=force||!el.logKey||el.scrollTop+el.clientHeight>=el.scrollHeight-32;
  const y=el.scrollTop;el.logKey=key;
  let html='';
  for(const raw of rows){
    if(filter && !raw.toLowerCase().includes(filter))continue;
    const r=logParts(raw);
    if(level!=='all' && r.type!==level)continue;
    html+=`<div class="line ${r.type}"><time>${esc(r.time)}</time><span>${r.level?'<b>'+esc(r.level)+'</b>':''}${esc(r.line)}</span></div>`;
  }
  el.innerHTML=html||empty(lines.length?'Совпадений нет':'Здесь появятся сообщения сервера','console');
  el.scrollTop=follow?el.scrollHeight:y;
}
function updateConsole(){
  if(!$('#cmd'))return;
  $('#cmd').placeholder=st.ready?'Введите команду…':'Запустите сервер для ввода команд';
  if($('#conStatus'))$('#conStatus').textContent=statusText();
  writeLog(st.log);
  if($('#perf')){
    const ms=st.log.findLast(v=>/Average time per tick:/.test(v))?.match(/tick: ([\d.,]+)ms/)?.[1];
    const tps=st.log.findLast(v=>/\[⚡\]\s+\*?\d+\.\d+,/.test(v))?.match(/\[⚡\]\s+\*?(\d+\.\d+),/)?.[1];
    const paper=st.log.findLast(v=>/TPS from last .*?:/i.test(v))?.match(/TPS from last [^:]+:\s*\*?([\d.]+)/i)?.[1];
    const values=[ms?ms+' мс/тик':'',tps||paper?(tps||paper)+' TPS':''].filter(Boolean);
    $('#perf').textContent=st.ready&&values.length?'Последний замер   ·   '+values.join('   ·   '):'';
  }
}
function allNames(){return [...new Set([...st.online,...st.known,...st.ops,...st.bans,...st.whitelist])]}
function avatar(name){
  let h=0;
  for(const c of name)h=(Math.imul(h,31)+c.charCodeAt(0))>>>0;
  const [hair,face,eye,edge]=[
    ['#422c2a','#d99769','#486ed0','#955842'],['#182638','#fdbe90','#258a71','#954b41'],['#a4542b','#ffd2a0','#397f68','#cc764a'],
    ['#c7c6db','#ffe2ce','#57467e','#e0947b'],['#456976','#efaa87','#4c5681','#995439'],['#4a3727','#b87751','#385748','#76452f']
  ][h%6];
  return `<svg class="avatar" viewBox="0 0 8 8" aria-hidden="true" shape-rendering="crispEdges">
  <path fill="${face}" d="M0 0h8v8H0z"/><path fill="${hair}" d="M0 0h8v4H7V3H${2+h%4}V2H1v2H0z"/>
  <path fill="#fff" d="M1 4h6v1H1z"/><path fill="${face}" d="M3 4h2v1H3z"/>
  <path fill="${eye}" d="M2 4h1v1H2zM5 4h1v1H5z"/><path fill="${edge}" d="M3 6h2v1H3z"/>
  <path fill="#0002" d="M0 7h8v1H0zM0 2h1v5H0z"/></svg>`;
}
function playerRow(name,small=false){
  const on=st.online.includes(name),ban=st.bans.includes(name),op=st.ops.includes(name);
  return `<button type="button" class="user" data-act="user" data-name="${esc(name)}">
    ${avatar(name)}<strong>${esc(name)}</strong>${op?'<small class="tag">OP</small>':''}
    ${!small&&st.whitelist.includes(name)?'<small class="tag">Белый список</small>':''}
    <span class="presence ${ban?'red':on?'green':''}"><i class="dot"></i>${ban?'Бан':on?'В игре':st.count==null||st.count>st.online.length?'Нет данных':'Не в сети'}</span>${icon(small?'more':'right',17)}</button>`;
}
function updatePlayers(){
  if(!$('#playerList'))return;
  const mode=$('#playerFilter').value, term=$('#playerQuery').value.toLowerCase();
  const names=(mode==='all'?allNames():st[mode]).filter(n=>n.toLowerCase().includes(term));
  replace($('#playerList'),names.map(n=>playerRow(n)).join('')||empty(mode==='online'&&st.count==null?serverText('Онлайн неизвестен','Online count unknown'):'Нет игроков по этому фильтру','users'));
  $('#playerInfo').textContent=st.count==null?serverText('Онлайн неизвестен','Online count unknown'):`${st.count} из ${st.max} в сети`;
  let msg='';
  if(!st.ready)msg=note('Список хранится на сервере. Для выполнения команд запустите сервер.');
  else if(st.count==null)msg=note(serverText('Сервер не сообщает число игроков. Проверьте /list в консоли.','The server does not report player counts. Check /list in the console.'),'warn');
  else if(st.count>st.online.length)msg=note('Список онлайна неполный. Проверьте /list в консоли.','warn');
  replace($('#playerNote'),msg);
}
function playerDialog(name=''){
  const ops={kick:'Исключить из игры',ban:'Заблокировать',pardon:'Снять блокировку',op:'Сделать оператором',deop:'Снять права оператора',add:'Добавить в белый список',remove:'Удалить из белого списка',mode:'Изменить игровой режим',tp:'Телепортировать',tell:'Личное сообщение',give:'Выдать предмет',clear:'Очистить инвентарь',heal:'Восстановить здоровье'};
  if(name){
    delete ops[st.ops.includes(name)?'op':'deop'];
    delete ops[st.bans.includes(name)?'ban':'pardon'];
    delete ops[st.whitelist.includes(name)?'add':'remove'];
  }
  const opts=Object.entries(ops).map(([v,t])=>`<option value="${v}">${t}</option>`).join('');
  modal('Управление игроком',`<label class="stack">Ник игрока<input id="nick" autocomplete="off" maxlength="16" value="${esc(name)}" placeholder="Ник Minecraft" ${name?'readonly':''}></label>
    <label class="stack">Действие<select id="action">${opts}</select></label><div id="extra"></div><div id="playerError"></div>
    ${!st.ready?note('Запустите сервер, чтобы выполнить действие.'):''}`,btn('agree','Продолжить','arrow','primary','ready'),()=>{
    const n=$('#nick').value.trim(),a=$('#action').value,v=$('#arg')?.value.trim()||'';
    const error=t=>replace($('#playerError'),note(t,'warn'));
    if(!/^[A-Za-z0-9_]{1,16}$/.test(n))return error('Используйте буквы A–Z, цифры и знак подчёркивания.');
    if(a==='tell'&&!v)return error('Введите сообщение.');
    if(a==='give'){$('#dialog').close();recipient=n;go('items');return}
    if(a==='tp'&&!/^(?:[A-Za-z0-9_]{1,16}|-?\d{1,8} -?\d{1,8} -?\d{1,8})$/.test(v))return error('Введите ник или три целые координаты через пробел.');
    
    const text=({add:'whitelist add '+n,remove:'whitelist remove '+n,mode:'gamemode '+v+' '+n,heal:'effect give '+n+' minecraft:instant_health 1 4'})[a]||a+' '+n+(v?' '+v:'');
    ask(ops[a]+'?',(a==='op'?operatorWarning()+' ':'')+'Команда /'+text,'Выполнить',()=>command(text),['op','clear','ban','kick','deop'].includes(a));
  });
  const extra=()=>{
    const a=$('#action').value,inputs={kick:'Причина (необязательно)',ban:'Причина (необязательно)',tell:'Сообщение',tp:'Ник или координаты X Y Z',give:''};
    $('#extra').innerHTML=a==='mode'?`<label class="stack">Режим<select id="arg">${options({survival:'Выживание',creative:'Творческий',adventure:'Приключение',spectator:'Наблюдатель'})}</select></label>`:
    inputs[a]?`<label class="stack">${inputs[a]}<input id="arg" maxlength="220" autocomplete="off"></label>`:a==='op'?note(operatorWarning(),'warn'):'';
    $('#playerError').textContent='';
  };
  $('#action').onchange=extra;extra();
}


document.addEventListener('click',async e=>{
  const b=e.target.closest('button');
  if(!b||b.disabled)return;
  if(task && (b.dataset.page==='library'||b.dataset.page==='wizard'||['language','selectServer','importServer'].includes(b.dataset.act)))return toast(task);
  if(b.dataset.page)return go(b.dataset.page);
  const a=b.dataset.act, n=b.dataset.name;
  if(!a)return;
  try {
    if(a==='menu')document.body.classList.toggle('menuOpen');
    else if(a==='close')$('#dialog').close();
    else if(a==='agree')await modalAction?.();
    else if(a==='hideToast')$('#toast').hidden=true;
    else if(a==='refresh'){
      guardEdits(refresh);
    }
    else if(a==='open')await request('open',{name:n||''});
    else if(a==='address'||a==='copy')toast(await request('copy',{text:b.dataset.text||$('.terminal')?.innerText||''}));
    else if(a==='players'||a==='console')go(a);
    else if(['start','stop','restart'].includes(a))await power(a);
    else if(a==='stats')await run('Запрос показателей…','stats');
    else if(a==='save')await command('save-all flush');
    else if(a==='bottom')$('.terminal').scrollTop=$('.terminal').scrollHeight;
    else if(a==='user')playerDialog(n);
    else if(!await platformAction(a,b)&&!await desktopAction(a,b))await extraAction(a,b);
  }catch(err){toast(err.message,true)}
});
document.addEventListener('input',e=>{
  if(e.target.id==='playerQuery')updatePlayers();
  if(e.target.id==='filter')writeLog(page==='logs'?fileLines:st.log,true);
});
document.addEventListener('change',e=>{
  switch(e.target.id){
    case 'mode':selected=e.target.value;localStorage.setItem('craft.mode.'+activeId,selected);updateStatus();break;
    case 'playerFilter':updatePlayers();break;
    case 'level':writeLog(page==='logs'?fileLines:st.log,true);break;
    case 'filename':loadLog();break;
    case 'radius':case 'dimension':$('#estimate').innerHTML='';break;
    case 'profileMode':changeProfile(e.target);break;
  }
});
document.addEventListener('submit',async e=>{
  e.preventDefault();
  if(e.target.id==='commandForm'&&!task){
    const c=$('#cmd'),value=c.value.trim();
    if(!value)return;
    historyCmd.push(value);historyPos=historyCmd.length;c.value='';
    await send(value);c.focus();
  }
  if(e.target.id==='editor')saveEditor();
});
document.addEventListener('keydown',e=>{
  if(e.key==='Escape'&&!$('#dialog').open&&!task){
    if(['wizard','files','settings'].includes(page)||document.body.classList.contains('menuOpen'))e.preventDefault();
    if(document.body.classList.contains('menuOpen'))document.body.classList.remove('menuOpen');
    else if(page==='settings'&&editGroup)guardEdits(()=>{editGroup='';renderEditor()});
    else if(page==='files'&&$('#fileText'))guardEdits(()=>renderFiles($('#page')));
    else if(page==='wizard')wizardBack();
    else if(['updates','about'].includes(page))window.exitAppSettings();
    else if(page==='migrate')go(isProxy(st?.core)||isUdpCore(st?.core)?'home':'settings');
  }
  if(e.target.id==='cmd'&&['ArrowUp','ArrowDown'].includes(e.key)){
    e.preventDefault();
    historyPos=Math.min(historyCmd.length,Math.max(0,historyPos+(e.key==='ArrowUp'?-1:1)));
    e.target.value=historyCmd[historyPos]||'';
  }
  if(e.key==='Enter'&&e.target.id==='proof')$('[data-act="agree"]').click();
});
window.addEventListener('DOMContentLoaded',async()=>{
  $('#hamburger').innerHTML=icon('menu');
  await libraryPage('library');
  window.startUpdates?.();
  const resume=sessionStorage.getItem('craft.resume');
  sessionStorage.removeItem('craft.resume');
  if(resume){
    const target=JSON.parse(resume);
    if(pool.some(s=>s.id===target.id&&s.present)){await openServer(target.id);if(st&&Object.hasOwn(pages,target.page))go(target.page)}
  }
  async function pulse(){
    if(!document.hidden){ if(page==='library')await loadLibrary();else if(activeId&&page!=='wizard')await poll(); }
    setTimeout(pulse,st?.running?2100:4200);
  }
  setTimeout(pulse,2600);
  document.addEventListener('visibilitychange',()=>{if(!document.hidden)poll()});
});
