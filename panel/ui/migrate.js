(()=>{
'use strict';
const t=(ru,en)=>window.language==='en'?en:ru;
const paper=key=>['Paper','Folia','Velocity'].includes(key);
const action=(id,label,pic,style='soft')=>`<button type="button" class="${style}" data-change="${id}">${icon(pic,16)}${esc(label)}</button>`;
const choices=items=>items.map(v=>`<option value="${esc(v)}">${esc(v)}</option>`).join('');
const spinner=title=>`<div class="row"><i class="spinner"></i>${esc(title)}</div>`;
const registered=()=>t('Установлено','Installed');
const noData=()=>t('Нет данных','Unknown');

window.renderMigration=async()=>{
  const sid=activeId,box=$('#page'),area=document.createElement('section');
  area.className='mg-body';
  const back=isProxy(st.core)||isUdpCore(st.core)?'home':'settings';
  const breadcrumb=`<div class="cp-crumb"><button class="soft" type="button" data-page="${back}">${icon('back',16)}${t('Назад','Back')}</button>
    <span>${esc(pages[back][0])}</span>${icon('right',14)}<strong>${t('Версия и ядро','Version and engine')}</strong></div>`;
  box.innerHTML=breadcrumb;
  box.append(area);
  const valid=()=>area.isConnected&&activeId===sid&&page==='migrate';
  const find=name=>area.querySelector('[data-mg="'+name+'"]');
  const control=name=>area.querySelector('[data-change="'+name+'"]');
  area.innerHTML=spinner(t('Чтение параметров запуска…','Reading launch settings…'));
  let info;
  try {info=await request('migrateInfo')}catch(e){if(valid())area.innerHTML=note(e.message,'warn');return}
  if(!valid())return;
  const start=info.core,version=info.current;
  const row=(name,value)=>`<div><dt>${esc(name)}</dt><dd>${esc(value||noData())}</dd></div>`;
  const field=(name,label)=>`<label class="stack">${esc(label)}<select data-mg="${name}"></select></label>`;
  const changeWord=t('Изменить версию','Change version'),updateWord=t('Обновить сервер','Update server');
  const checkButton=action('check',t('Проверить обновления','Check for updates'),'refresh');
  const contactField=`<label data-mg="contactLabel" class="stack" ${paper(start)?'':'hidden'}>${t('Публичный контакт для PaperMC','Public contact for PaperMC')}<input type="text" maxlength="140" placeholder="E-mail / HTTPS URL" data-mg="contact" value="${esc(localStorage.getItem('craft.paperContact')||'')}">
    <span>${t('Контакт передаётся PaperMC только для получения сборок.','Contact is sent to PaperMC only for build requests.')}</span></label>`;
  const current=`<div class="body">
    <dl class="mg-meta">${row(t('Ядро','Engine'),start)+row('Minecraft',version)+row(t('Сборка','Build'),info.build)+row('Java',st.major||'—')}</dl>
    ${contactField}
    <div data-mg="updates" role="status"></div>
    ${info.block?note(info.block,'warn'):st.legacy?note(t('BAT привязаны к Fabric 26.4. Переход сохранит исходную папку, проверит управляемую копию и переключит на неё эту запись. Выберите ту же сборку для перехода к настройкам Java и именованным мирам. Для возврата доступен откат.','The original BAT files require Fabric 26.4. The panel will keep that folder intact and switch this entry to a tested managed copy. Select the same build to enable Java settings and named worlds. Rollback is available.')):''}</div>`;
  const picker=`<div class="body">
    <div data-mg="history"></div>
    <div class="mg-fields">${field('core',t('Ядро','Engine'))+field('version','Minecraft')+field('build',t('Сборка или загрузчик','Build or loader'))}</div>
    <div data-mg="details" role="status"></div>
    <div class="mg-action">${action('plan',changeWord,'layers','primary')}
      <span>${t('Перед применением вы увидите проверку совместимости и запрос подтверждения.','Review compatibility before confirming any changes.')}</span></div></div>`;
  const rollback=info.rollback;
  const prev=rollback?`<div class="body"><div class="mg-action"><div>
      <strong>${esc(rollback.core)} · Minecraft ${esc(rollback.version)}</strong>
      <p class="filepath">${esc(rollback.path)}</p></div>
      ${action('undo',t('Откатить','Roll back'),'backup')}</div>
      <span>${t('Откат вернёт прежний мир. Прогресс с момента перехода останется в текущей папке.','Restores the previous world. Recent progress remains in the current folder.')}</span></div>`:'';
  area.innerHTML=card(registered(),current,checkButton)
      +(info.block?'':card(t('Целевая версия','Target version'),picker,action('reload',t('Обновить список','Reload versions'),'refresh')))
      +(prev?card(t('Предыдущее состояние','Previous state'),prev):'');
  const core=find('core'),game=find('version'),build=find('build'),details=find('details'),notice=find('updates');
  const contact=()=>find('contact').value.trim();
  const currentData=()=>({core:core.value,version:game.value,build:build.value,contact:paper(core.value)?contact():''});
  let serial=0,working=false;
  const toggle=locked=>{
    for(const el of area.querySelectorAll('button,select,input'))el.disabled=locked;
    if(!locked&&core){
      control('plan').disabled=!build.value||(!st.legacy&&start===core.value&&version===game.value&&info.build===build.value);
      game.disabled=!game.value;
      build.disabled=!build.value;
    }
  };
  const displayCheck=data=>{
    if(!data.changes.length){
      notice.innerHTML=note(data.warning||(data.offline?t('Нет соединения. Показаны сохранённые данные.','Offline. Showing cached data.'):t('Новых стабильных версий не найдено.','No newer stable releases found.')));
      return;
    }
    const change=data.changes[0],what=change.type==='game'?'Minecraft':t('Сборка','Build');
    const target=change.type==='game'?change.latest:version;
    const message=`${what} ${change.current} → ${change.latest}`;
    notice.innerHTML=`<div class="mg-release"><div><strong>${esc(message)}</strong>
      ${change.date?`<span>${esc(change.date.slice(0,10))}</span>`:''}
      ${change.notes?`<p>${esc(change.notes)}</p>`:''}
      <p>${esc(change.warning)}</p></div>
      ${info.block?'':action('update',updateWord,'download')}</div>`+
      (data.offline?note(t('Показаны данные из кеша. Для установки нужен интернет.','Cached data. Internet is required for installation.')):'');
    if(control('update'))control('update').onclick=async()=>{
      if(task||working||!valid())return;
      core.value=start;
      if(await load(target,true)){
        if(game.value!==target)return;
        if(change.type==='build')build.value=change.latest;
        if(build.value)await plan(updateWord);
      }
    };
  };
  const load=async(selected,force=false,exact=false)=>{
    if(!valid()||working)return false;
    const id=++serial;
    const kind=core.value;
    build.innerHTML=game.innerHTML='';
    find('contactLabel').hidden=!paper(kind)&&!paper(start);
    if(paper(kind)&&!contact()){
      details.innerHTML=note(t('Введите контакт PaperMC выше и нажмите «Обновить список».','Enter your PaperMC contact above, then reload versions.'));
      toggle(false);return false;
    }
    toggle(true);
    details.innerHTML=spinner(t('Получаю доступные версии…','Loading compatible versions…'));
    try{
      const data=await request('wizardBuilds',{core:kind,version:selected,catalog:!exact,contact:paper(kind)?contact():'',force});
      if(!valid()||id!==serial)return false;
      const games=data.versions.filter(v=>!v.includes('-')&&!data.experimental?.includes(v));
      const stable=data.builds.filter(v=>!v.beta);
      game.innerHTML=choices(games);
      game.value=data.version;
      build.innerHTML=choices(stable.map(b=>b.build));
      if(!game.value||!build.value){
        details.innerHTML=note(t('Для этой версии нет стабильной сборки. Выберите другую версию или ядро.','No stable build is available. Choose another release or engine.'),'warn');
        if(!game.value&&games.length){game.insertAdjacentHTML('afterbegin','<option value="">—</option>');game.value=''}
        return false;
      }
      const hint=data.offline?t('Показан кеш. Для установки потребуется интернет.','Offline cache. Installation needs an internet connection.'):t('Только стабильные сборки. Java подбирается автоматически.','Stable builds only. Java is selected automatically.');
      details.innerHTML=`<span>${esc(hint)}</span>`;
      return true;
    }catch(e){if(valid()&&id===serial)details.innerHTML=note(e.message,'warn');return false}
    finally{if(valid()&&id===serial){toggle(false);if(game.options.length>1)game.disabled=false}}
  };
  const commit=async(op,body)=>{
    if(!valid()||task)return;
    const title=op==='migrateUndo'?t('Создаю архив и возвращаю предыдущую версию…','Backing up and restoring previous version…'):t('Остановка, архивирование, установка и локальная проверка…','Stopping, backing up, installing and testing locally…');
    if(await run(title,op,body,true)){
      await loadLibrary();
      if(activeId===sid){
        await openServer(sid);
        if(st&&activeId===sid){page='migrate';renderPage();updateStatus()}
      }
    }
  };
  const stopText=()=>st.running?t('Подключённых игроков — ','Players online — ')+(st.count??t('неизвестно','unknown'))+t('. Сервер сохранит мир и отключит игроков. ','. The server will save and disconnect players. '):'';
  const plan=async title=>{
    if(!valid()||task||working)return;
    working=true;toggle(true);
    const data=currentData();
    details.innerHTML=spinner(t('Проверяю совместимость…','Checking compatibility…'));
    try{
      const result=await request('migratePlan',data);
      if(!valid())return;
      const summary=`${t('Миры','Worlds')} · ${result.worlds}    ${t('Моды','Mods')} · ${result.mods}    ${t('Плагины','Plugins')} · ${result.plugins}    ${t('Настройки','Configs')} · ${result.configs}`;
      details.textContent=summary;
      const confirm={...data,proof:result.proof,confirm:'CHANGE',session:st.session,downgrade:result.down?'DOWNGRADE':''};
      const script=t('Создам ZIP и проверю новую копию рядом с исходной. При необходимости установлю Java. После проверки библиотека переключится на новую папку. Сервер останется остановленным.','A ZIP backup and sibling copy will be created. Java will be installed if needed. After a successful local start the library will use the new folder. The server will stay stopped.');
      const risk=t('Смена ядра или версии может повредить сохранения. Создать проверенную резервную копию и продолжить?','Changing versions or engines may damage saved data. Create a verified backup and continue?');
      const warning=stopText()+script+' '+result.warnings.join(' ')+' '+risk;
      const heading=`${start} ${version} → ${data.core} ${data.version} · ${data.build} · Java ${result.major}`;
      ask(title+'?',heading+'. '+summary+'. '+warning,t('Создать копию и перейти','Back up and switch'),()=>commit('migrateApply',confirm),true,result.down?'DOWNGRADE':'');
    }catch(e){if(valid())details.innerHTML=note(e.message,'warn')}
    finally{working=false;if(valid())toggle(false)}
  };
  control('check').onclick=async()=>{
    if(!valid()||task||working)return;
    working=true;toggle(true);
    notice.innerHTML=spinner(t('Проверяю обновления…','Checking for updates…'));
    try{
      const data=await request('migrateCheck',{contact:paper(start)?contact():'',refresh:true});
      if(valid())displayCheck(data);
    }catch(e){if(valid())notice.innerHTML=note(e.message,'warn')}
    finally{working=false;if(valid())toggle(false)}
  };
  if(rollback)control('undo').onclick=()=>{
    if(task||working||!valid())return;
    const session=st.session;
    const warning=stopText()+t('После архивации библиотека переключится на прежнюю папку. Текущая папка сохранится. Сервер останется остановленным.','After backup, the library will use the previous folder. The current folder will be kept. The server will stay stopped.');
    ask(t('Вернуться к ','Restore ')+rollback.core+' '+rollback.version+'?',warning,t('Откатить','Restore'),()=>commit('migrateUndo',{confirm:'UNDO',proof:rollback.proof,session}),true);
  };
  if(core){
    core.innerHTML=choices(info.cores);
    core.value=start;
    EngineUI.historyPicker(find('history'),{
      cores:info.cores,stableOnly:true,contact,blocked:()=>working||core.disabled,
      select:(engine,target,_,address)=>{
        core.value=engine;
        if(paper(engine))find('contact').value=address;
        load(target,false,true);
        find('history').querySelector('summary').focus();
      }
    });
    core.onchange=()=>load(game.value||version);
    game.onchange=()=>load(game.value);
    build.onchange=()=>toggle(false);
    control('plan').onclick=()=>plan(changeWord);
    control('reload').onclick=()=>load(game.value||version,true);
    await load(version);
  }
};
})();
