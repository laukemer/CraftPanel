(()=>{
'use strict';
const t=(ru,en)=>window.language==='en'?en:ru;
const textDate=s=>{const d=new Date(s);return s&&Number.isFinite(d.getTime())?d.toLocaleString(window.language==='en'?'en-US':'ru-RU',{dateStyle:'medium',timeStyle:'short'}):'—'};
const action=(id,label,pic,style='soft',extra='')=>`<button type="button" class="${style}" data-up="${id}" ${extra}>${pic?icon(pic,17):''}${esc(label)}</button>`;
const load=(key,fallback)=>{try{return JSON.parse(localStorage.getItem('craft.'+key))||fallback}catch{return fallback}};
const save=(key,value)=>{try{localStorage.setItem('craft.'+key,JSON.stringify(value))}catch{}};
const back=()=>st?(isProxy(st.core)||isUdpCore(st.core)?'home':'settings'):'library';
window.exitAppSettings=()=>go(back());
let app, timer, announce='', installing=false, checking=false, pendingName='', error='', lastRefresh=0;
const config=load('serverChecks',{hours:12,notify:true,ignored:[]});
const cache=load('serverReleases',{});
const listFor=s=>cache[s.id]?.version===s.version&&cache[s.id]?.core===s.core?cache[s.id]:null;
const listed=s=>(listFor(s)?.changes||[]).filter(v=>!config.ignored.includes(s.id+':'+v.id));
const onSettings=()=>['updates','about'].includes(page);
function paintBadges(){
  const alert=app?.options?.notify&&['ready','available'].includes(app.status)&&app.options.deferred!==app.latest;
  for(const a of $$('[data-page="updates"]'))a.classList.toggle('has-update',!!alert);
  if(page==='library')paintLibrary();
  if($('#cpVersion')&&app)$('#cpVersion').textContent='v'+app.current;
}
window.updateNavigation=()=>`<small>CraftPanel</small>`+['updates','about'].map((k,i)=>`<button type="button" data-page="${k}" aria-label="${pages[k][0]}" title="${pages[k][0]}" aria-current="${page===k?'page':'false'}">${icon(i?'shield':'download',19)}<span>${pages[k][0]}</span></button>`).join('');
window.updateChoices=()=>['updates','about'].map((k,i)=>`<button class="cp-choice" data-page="${k}">${icon(i?'shield':'download',22)}<span><strong>${pages[k][0]}</strong><small>${i?'Версия и ссылки':'Программа и серверы'}</small></span>${icon('right',17)}</button>`).join('');
window.checkGroupButton=()=>action('all',t('Проверить обновления','Check updates'),'refresh','soft');
window.updateBadge=s=>listed(s).length?action('details',t('Доступно обновление','Update available'),'download','up-badge',`data-sid="${s.id}"`):'';
const flag=(name,label,checked,disabled=false)=>`<label class="up-opt"><input type="checkbox" data-pref="${name}" ${checked?'checked':''} ${disabled?'disabled':''}><span>${label}</span></label>`;
function appBody(){
  if(!app)return error?note(error,'warn'):'<div class="splash"><i class="spinner"></i></div>';
  const {status,options:o}=app;
  const busy=['checking','downloading'].includes(status);
  const title=({idle:t('Проверка не выполнялась','Not checked yet'),checking:t('Проверяем GitHub…','Checking GitHub…'),current:t('Установлена последняя версия','You are up to date'),downloading:t('Скачивание обновления','Downloading update'),ready:t('Подпись и файлы проверены','Signature and package verified'),available:t('Доступно обновление','Update available'),error:t('Проверка не завершена','Check incomplete')})[status];
  const actions=busy?action('cancel',status==='downloading'?'Отменить загрузку':'Отменить проверку','close'):
    (status==='available'?action('get','Скачать и установить','download','primary'):status==='ready'?action('install','Установить и перезапустить','refresh','primary'):'')+
    action('check','Проверить обновления','refresh',status==='available'||status==='ready'?'soft':'primary')+
    (['available','ready'].includes(status)&&o.deferred!==app.latest?action('later','Обновить позже','time'):'');
  return `<div class="up-layout"><section class="card up-main"><div class="up-title"><img src="icon.png" width="50" height="50" alt=""><div><small>CraftPanel · Windows x64</small><h2 role="status">${esc(title)}</h2></div></div>
    ${status==='downloading'?`<div class="row"><progress max="100" value="${app.percent}"></progress><b>${app.percent}%</b></div>`:''}
    ${status==='error'?note(app.error,'warn'):''}
    <dl>${[[t('Установлено','Installed'),'v'+app.current],[t('Последний выпуск','Latest release'),app.latest?'v'+app.latest:'—'],[t('Проверено','Checked'),textDate(o.checkedAt)],[t('Дата выпуска','Published'),textDate(app.published)],[t('Размер загрузки','Download size'),app.size?size(app.size):'—']].map(([k,v])=>`<div><dt>${k}</dt><dd>${esc(v)}</dd></div>`).join('')}</dl>
    <div class="row wrap">${actions}</div>
    ${app.notes?`<details class="up-notes" ${status==='available'?'open':''}><summary>${t('Что изменилось','Release notes')}</summary><p>${esc(app.notes)}</p></details>`:''}
    </section>
    <section class="card up-main"><h2>${t('Настройки обновления','Update settings')}</h2>
    <label class="stack">${t('Канал обновлений','Release channel')}<select id="upChannel" ${busy?'disabled':''}>${options({stable:t('Стабильный','Stable'),preview:t('Экспериментальный','Preview')},o.channel)}</select></label>
    ${flag('autoCheck',t('Проверять при запуске','Check on startup'),o.autoCheck,busy)}
    ${flag('autoFetch',t('Скачивать автоматически','Download automatically'),o.autoFetch,busy)}
    ${flag('notify',t('Сообщать о новых версиях','Notify on new versions'),o.notify,busy)}
    ${flag('onExit',t('Устанавливать при выходе','Install on exit'),o.onExit,busy)}
    <small>${t('Для приватных выпусков нужен вход через GitHub CLI. Если работают серверы, установка будет отложена.','Sign in with GitHub CLI for private releases. Installation is deferred while servers are active.')}</small></section></div>`;
}
function about(){
  if(!app)return appBody();
  return `<section class="card up-main up-about"><div class="up-title"><img src="icon.png" width="64" height="64" alt=""><div><h2>CraftPanel</h2><p>v${esc(app.current)} · Windows x64</p></div></div>
    <p>${t('Локальное управление серверами Minecraft Java и Bedrock.','Local server manager for Minecraft Java and Bedrock.')}</p>
    <dl><div><dt>${t('Дата сборки','Build date')}</dt><dd>${textDate(app.date)}</dd></div><div><dt>GitHub</dt><dd>${esc(app.repo)}</dd></div></dl>
    <div class="row wrap">${action('check','Проверить обновления','refresh','primary')+action('repo','GitHub','link')+action('notes','Список изменений','file')}</div></section>`;
}
function serverPane(){
  const rows=pool.filter(x=>x.present).map(s=>{
    const ref=listFor(s),items=listed(s);
    return `<section class="up-row"><div class="up-line"><div><strong>${esc(s.name)}</strong><small>${esc(s.core)} ${esc(s.version)} · ${ref?textDate(ref.date):'—'}</small></div>
      ${action('manage',t('Версия и ядро','Version and engine'),'layers','soft',`data-sid="${s.id}"`)}</div>
      ${items.map((v,i)=>`<div class="up-change"><div><strong>${esc(v.title||({game:'Minecraft',build:s.core,pack:'Модпак'})[v.type])} · ${esc(v.current)} → ${esc(v.latest)}</strong>
        <small>${esc([v.date?textDate(v.date):'',v.warning].filter(Boolean).join(' · '))}</small>${v.notes?`<details class="up-notes"><summary>Изменения</summary><p>${esc(v.notes)}</p></details>`:''}</div>
        <div class="row wrap">${action('apply',t('Открыть','Open'),'arrow','soft',`data-sid="${s.id}" data-idx="${i}"`)}
        ${action('ignore',t('Скрыть версию','Ignore version'),'close','',`data-sid="${s.id}" data-idx="${i}"`)}</div></div>`).join('')}
      ${ref?.warning?`<small>${esc(ref.warning)}</small>`:ref&&!items.length?`<small>${t('Нет новых предложений','No new suggestions')}</small>`:''}</section>`;
  }).join('');
  return card(t('Игровые серверы','Game servers'),`<div class="up-servers"><div class="row wrap"><label>${t('Проверять','Check')} <select id="upPeriod">${options({'0':'Вручную','1':'Каждый час','6':'Раз в 6 часов','12':'Раз в 12 часов','24':'Ежедневно'},String(config.hours))}</select></label>
    ${flag('servers','Уведомления',config.notify)} ${config.ignored.length?action('reset','Показать скрытые','refresh'):''}</div>
    <details class="up-notes" id="upPaper"><summary>PaperMC · ${t('Контакт для проверки версий','Contact for version checks')}</summary>
      <label class="stack">${t('Публичный URL или e-mail','Public URL or email')}<input id="upContact" maxlength="140" autocomplete="off" value="${esc(localStorage.getItem('craft.paperContact')||'')}"></label>
      <small>${t('Если заполнить, контакт сохранится на этом ПК и будет передаваться PaperMC для проверок Paper, Folia и Velocity. Очистите поле и сохраните для отключения.','Optional. Stored on this PC and sent to PaperMC for Paper, Folia and Velocity checks. Clear and save to disable.')}</small>
      ${action('contact','Сохранить','save')}</details>
    <small>${t('Обновление сервера требует вашего подтверждения.','Server updates require confirmation.')}</small>
    ${checking?`<div class="row" role="status"><i class="spinner"></i>${esc(pendingName)}</div>`:''}
    ${rows||empty('Нет подключённых серверов','server')}</div>`,action('all',t('Проверить все','Check all'),'refresh','soft',checking?'disabled':''));
}
window.renderAppSettings=()=>{
  const el=$('#page');
  el.innerHTML=`<div class="cp-crumb"><button class="soft" type="button" data-page="${back()}">${icon('back',16)}Назад</button><span>${pages[back()][0]}</span>${icon('right',14)}<strong>${pages[page][0]}</strong></div><div id="upApp"></div><div id="upServers"></div>`;
  renderApp();renderServers();
};
function renderApp(){if($('#upApp'))replace($('#upApp'),page==='about'?about():appBody());paintBadges()}
function renderServers(){
  if(!$('#upServers')||page!=='updates')return;
  const keep=$('#upPaper')?.open,value=$('#upContact')?.value,editing=document.activeElement?.id==='upContact';
  replace($('#upServers'),serverPane());
  if(keep){$('#upPaper').open=true;$('#upContact').value=value;if(editing)$('#upContact').focus()}
}

async function processApp(action,extra={}){
  clearTimeout(timer);
  try{
    app=await request('appUpdate',{action,...extra});
    if(!app?.options)return;
    error='';renderApp();
    if(['checking','downloading'].includes(app.status)){timer=setTimeout(()=>processApp('status'),450);return}
    if(installing){
      installing=false;
      if(app.status==='ready')await install();
    }
    if(['ready','available'].includes(app.status)&&app.options.notify&&app.options.deferred!==app.latest&&announce!==app.latest){
      announce=app.latest;toast('Доступно обновление CraftPanel '+app.latest);
    }
    if(app.status==='error'&&onSettings())error=app.error;
  }catch(e){error=e.message;installing=false;if(onSettings())toast(error,true)}
}
async function install(){
  try{await request('appInstall',{confirm:'INSTALL'})}catch(e){toast(e.message,true)}
}
async function inspectServer(s,refresh){
  const changes=[],warning=[];
  const old=listFor(s),sid=s.id;
  try{
    const r=await request('migrateCheck',{sid,refresh,contact:localStorage.getItem('craft.paperContact')||''});
    if(r.offline)warning.push('Список версий из кеша.');
    if(r.warning)warning.push(r.warning);
    changes.push(...r.changes);
  }catch(e){warning.push(e.message);changes.push(...(old?.changes||[]).filter(v=>['game','build'].includes(v.type)))}
  try{
    const {installed:i}=await request('packMeta',{sid});
    if(i&&i.source!=='local'){
      const data=await request('packVersions',{sid,source:i.source,project:i.project,version:i.version,loader:i.core.toLowerCase(),offset:0});
      const p=data.items.find(x=>x.server!=='unsupported');
      const current=data.items.findIndex(x=>x.versionId===i.versionId);
      if(p&&p.versionId!==i.versionId&&current>data.items.indexOf(p))changes.push({type:'pack',id:'pack-'+i.project+'-'+p.versionId,title:i.title,current:i.label,latest:p.label,date:p.date,warning:'Сохраните копию перед обновлением сборки.'});
      else if(p&&current<0)warning.push('Установленный выпуск отсутствует на первой странице каталога. Сравните сборки вручную.');
    }
  }catch(e){warning.push(e.message)}
  if(!isProxy(s.core)&&!isUdpCore(s.core)&&s.core!=='Vanilla'){
    let skipped=0;
    try{
      const data=await request('contentList',{sid});
      for(const f of data.items.filter(x=>x.enabled&&x.project&&x.source&&x.source!=='github')){
        try{
          const r=await request('contentCheck',{sid,file:f.file});
          if(!r.current)changes.push({type:'content',id:f.source+'-'+f.project+'-'+r.rel,title:r.title,current:f.label||f.ver||f.name,latest:r.label||r.name,date:r.date,notes:r.notes,warning:'Проверьте зависимости в каталоге.'});
        }catch{skipped++}
      }
    }catch{skipped++}
    if(skipped)warning.push('Не удалось проверить часть компонентов. Откройте каталог для повторной проверки.');
  }
  cache[sid]={core:s.core,version:s.version,date:Date.now(),changes,warning:warning.join(' ')};
  save('serverReleases',cache);
  if(config.notify&&!refresh&&listed(s).some(x=>!old?.changes?.some(y=>y.id===x.id)))toast('Доступно обновление · '+s.name);
}
async function scan(refresh=false){
  if(checking||(!refresh&&!config.hours))return;
  checking=true;pendingName=t('Загрузка каталога…','Loading catalog…');renderServers();
  try{
    if(refresh||!pool.length)await loadLibrary();
    const interval=config.hours*3600000;
    if(refresh||Date.now()-lastRefresh>interval){
      await Promise.allSettled([request('wizardMeta',{force:refresh}),request('wizardMeta',{java:true,force:refresh})]);lastRefresh=Date.now();
    }
    for(const s of pool.filter(x=>x.present)){
      if(!refresh&&Date.now()-(listFor(s)?.date||0)<interval)continue;
      pendingName=s.name;renderServers();
      await inspectServer(s,refresh);paintBadges();
    }
  }catch(e){if(refresh)toast(e.message,true)}
  finally{checking=false;pendingName='';renderServers();paintBadges()}
}
window.refreshUpdates=()=>processApp('check');
window.startUpdates=()=>{
  processApp('startup');
  setTimeout(()=>scan(),1500);
  setInterval(()=>scan(),600000);
};
document.addEventListener('change',async e=>{
  const el=e.target;
  if(el.id==='upPeriod'||el.dataset.pref==='servers'){
    if(el.id==='upPeriod')config.hours=Number(el.value);else config.notify=el.checked;
    save('serverChecks',config);return;
  }
  if(!el.dataset.pref&&el.id!=='upChannel')return;
  const input={channel:$('#upChannel').value};
  for(const key of ['autoCheck','autoFetch','notify','onExit'])input[key]=$('[data-pref="'+key+'"]').checked;
  await processApp('options',input);
  if(el.id==='upChannel')processApp('check');
});
document.addEventListener('click',async e=>{
  const b=e.target.closest('button[data-up]');if(!b||task)return;
  const {up,sid,idx}=b.dataset,s=pool.find(x=>x.id===sid);
  try{
    if(up==='contact'){
      const input=$('#upContact'),value=input.value.trim();
      if(value&&!/^(https:\/\/[a-z\d.-]+\.[a-z]{2,}(?:\/[\w./~-]*)?|[a-z\d._+-]+@[a-z\d.-]+\.[a-z]{2,})$/i.test(value))return toast('Проверьте URL или адрес почты.',true);
      if(value)localStorage.setItem('craft.paperContact',value);else localStorage.removeItem('craft.paperContact');
      toast(value?'Контакт сохранён':'Контакт удалён');return;
    }
    if(up==='repo'||up==='notes')return await request('projectSite',{url:'https://github.com/'+app.repo+(up==='notes'?'/releases':'')});
    if(up==='all'||up==='details'){
      if(page!=='updates')go('updates');
      if(up==='all')await scan(true);
      else if(s)$$('#upServers [data-up="manage"]').find(x=>x.dataset.sid===sid)?.focus();
      return;
    }
    if(up==='reset'){config.ignored=[];save('serverChecks',config);renderServers();paintBadges();return}
    if(s){
      const item=listed(s)[Number(idx)];
      if(up==='ignore'&&item){config.ignored.push(sid+':'+item.id);save('serverChecks',config);renderServers();paintBadges();return}
      if(up==='manage'||item){
        if(!st||activeId!==sid)await openServer(sid);
        if(st&&activeId===sid)go(item?.type==='content'?'content':item?.type==='pack'?'files':'migrate');
      }
      return;
    }
    if(up==='check'&&page==='about')go('updates');
    if(['get','install'].includes(up)){
      const library=await request('library');
      if(library.entries.some(s=>s.running))return toast('Работают серверы. Сначала остановите их штатно.',true);
      return ask('Обновить CraftPanel?','После проверки подписи программа закроется и запустится снова. Данные серверов останутся в своих папках.','Обновить',async()=>{
        if(up==='install')return install();
        installing=true;await processApp('download');
      });
    }
    if(up==='cancel')installing=false;
    await processApp(up);
    if(up==='later')toast(t('Установка отложена','Update deferred'));
  }catch(e){toast(e.message,true)}
});
})();
