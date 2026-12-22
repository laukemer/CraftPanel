'use strict';
const serverText=(ru,en)=>window.language==='en'?en:ru;
function serverLabel(value){
  if(window.language!=='en')return value;
  return ({
    'Производительность':'Performance','Режим запуска, чанки и JVM':'Launch mode, chunks and JVM',
    'Список серверов':'Server list','Название и значок в Minecraft':'Name and icon in Minecraft',
    'Мобы':'Mobs','Появление, поведение и добыча':'Spawning, behaviour and drops',
    'Настройки старых профилей BAT':'Original BAT launch profiles',
    'Появление монстров':'Monster spawning','Появление животных':'Animal spawning','Появление жителей':'Villager spawning',
    'Java и память':'Java and memory','Среда запуска и лимит памяти':'Runtime and memory limit',
    'Правила мира':'World rules','PvP и командные блоки':'PvP and command blocks',
    'Каталог сидов':'Seed catalog','Командные блоки':'Command blocks','Бои между игроками':'Player combat',
    [hints['Основные']]:'Applies at startup. Hardcore locks the difficulty to Hard. To change the game mode for returning players, enable Force game mode.'
  })[value]||value;
}
async function renderServerConfig(header){
  const mobs=editGroup==='Мобы',live=mobs||editGroup==='Правила мира',t=serverText;
  const title=serverLabel(editGroup),session=st.session;
  const loading=live?t('Читаю правила мира…','Reading world rules…'):t('Проверяю совместимость Java…','Checking Java compatibility…');
  $('#page').innerHTML=header+`<section class="sc-section" aria-live="polite"><div class="row"><i class="spinner"></i>${loading}</div></section>`;
  const host=$('.sc-section');
  const retry=btn('discard',t('Обновить','Refresh'),'refresh','soft','free');
  if(live&&(!st.ready||!st.managed)){
    host.innerHTML=card(title,`<div class="body">${note(t('Запустите сервер через панель и обновите правила. Minecraft хранит их в активном мире.','Launch the server from the panel, then refresh. Minecraft stores these rules in the active world.'))}</div>`,retry);
    return rules();
  }
  try{
    const data=await request('serverConfig',{section:mobs?'mobs':live?'rules':'runtime',session});
    if(!host.isConnected)return;
    if(live)renderLiveRules(host,data,title,retry);
    else renderRuntime(host,data,title);
  }catch(e){
    if(host.isConnected)host.innerHTML=card(title,`<div class="body">${note(e.message,'warn')}</div>`,retry);
  }
  rules();
}
function renderLiveRules(host,data,title,retry){
  const t=serverText,labels={
    spawn:t('Естественное появление мобов','Natural mob spawning'),
    monsters:t('Появление монстров','Monster spawning'),
    grief:t('Взаимодействие мобов с блоками','Mob griefing'),
    loot:t('Добыча с мобов','Mob drops'),
    phantoms:t('Появление фантомов','Phantom spawning'),
    pvp:t('Бои между игроками','Player combat'),commands:serverLabel('Командные блоки')};
  const items=Object.entries(labels).filter(([key])=>Object.hasOwn(data.names,key)).map(([key,name])=>{
    const active=data.values[key]==='true';
    const action=active?t('Выключить','Turn off'):t('Включить','Turn on');
    return `<div class="field sc-rule"><span>${name}<small>${esc(data.names[key])}</small></span>
      <div class="row"><span class="pill ${active?'on':''}">${active?t('Вкл.','On'):t('Выкл.','Off')}</span>
      <button type="button" class="soft" data-rule="ready" data-live="${key}" aria-label="${action} · ${name}">${action}</button></div></div>`;
  }).join('');
  host.innerHTML=card(title,`<div class="body"><p>${t('Правила действуют сразу для всего активного мира. После смены мира значения могут отличаться.','Changes take effect immediately in this world. Other worlds may use different rules.')}</p>
    <div class="fields sc-rules">${items}</div></div>`,retry);
  for(const button of host.querySelectorAll('[data-live]'))button.onclick=()=>{
    const key=button.dataset.live,old=data.values[key],enable=old==='false';
    const message=key==='commands'&&enable?t('Командные блоки в загруженных чанках смогут выполнять команды сервера.','Command blocks in loaded chunks will be able to run server commands.'):
      t('Изменение коснётся всех игроков в этом мире.','All players in this world will be affected.');
    const action=enable?t('Включить','Turn on'):t('Выключить','Turn off');
    ask(labels[key]+' · '+action+'?',message,action,async()=>{
      const values={section:editGroup==='Мобы'?'mobs':'rules',session:data.session,key,before:old,value:String(enable),confirm:'RULE'};
      await run(t('Проверяю изменение…','Verifying change…'),'serverRules',values);
      if(host.isConnected)renderEditor();
    },enable);
  };
}
function renderRuntime(host,data,title){
  const t=serverText,gbUnit=t('ГБ','GB');
  const optionsById={},found=data.runtimes.find(r=>r.current);
  if(!found)optionsById['']=t('Выберите Java','Choose Java');
  for(const runtime of data.runtimes){
    const text=runtime.installed?(runtime.label||t('Установлена','Installed')):t('Загрузить Temurin','Download Temurin');
    optionsById[runtime.id]=`Java ${runtime.major} · ${text}${runtime.current?t(' · Текущая',' · Current'):''}`;
  }
  before={runtime:found?.id||'',heap:String(data.heap)};
  const min=Math.max(1,data.minHeap),limit=gbUnit+' · '+min+'–128';
  host.innerHTML=card(title,`<form id="editor">
    <div class="body">
      <div class="sc-status"><div>${icon('server',20)}<strong>${esc(st.core)} · Minecraft ${esc(st.version)}</strong></div>
        <span class="tag">${t('Рекомендуется','Recommended')} Java ${data.minimum}</span></div>
      <div class="fields sc-runtime">
        <label class="stack">${t('Совместимая версия Java','Compatible Java version')}<select name="runtime" required>${options(optionsById,before.runtime)}</select></label>
        <label class="stack">${t('Лимит памяти','Memory limit')}, ${limit}<input type="number" step="1" name="heap" min="${min}" max="128" required value="${data.heap}"></label>
      </div>
      <div class="sc-java"></div>
      ${st.running?note(t('Остановите сервер перед сохранением.','Stop the server before saving.'),'warn'):''}
    </div><div class="actions">${btn('discard','Отменить изменения')}<button class="primary" data-rule="off">${icon('save',16)}Сохранить</button></div></form>`);
  const field=host.querySelector('select');
  field.onchange=()=>{
    const choice=data.runtimes.find(r=>r.id===field.value);
    if(!choice){
      host.querySelector('.sc-java').innerHTML=note(t('Текущая Java не прошла проверку или не найдена. Выберите совместимую версию.','The current runtime is missing or could not be verified. Select a compatible version.'),'warn');
      return;
    }
    const message=choice.installed?t('Версия и подпись Java проверены.','Java version and signature verified.'):
      t('Перед сохранением панель запросит разрешение на загрузку Temurin. Системная Java останется без изменений.','You will be asked to confirm the Temurin download. System Java will not change.');
    host.querySelector('.sc-java').innerHTML=note(message)+(choice.installed?`<p class="filepath">${esc(choice.path)}</p>`:'');
  };
  field.onchange();
  host.querySelector('form').runtimeState=data;
}
function saveServerRuntime(after){
  const t=serverText,form=$('#editor'),data=form.runtimeState;
  const {runtime,heap}=editorValues(),choice=data.runtimes.find(r=>r.id===runtime);
  if(!choice||!isDirty())return toast(t('Изменений нет.','No changes.'));
  const msg=[`Java ${choice.major} · ${heap} ${t('ГБ','GB')}.`];
  if(!choice.installed)msg.push(t('Панель загрузит Eclipse Temurin и проверит контрольную сумму и подпись.','The panel will download Eclipse Temurin and verify its checksum and signature.'));
  msg.push(t('Настройки вступят в силу при следующем запуске.','Settings apply at next startup.'));
  ask(t('Изменить параметры запуска?','Change launch settings?'),msg.join(' '),choice.installed?t('Сохранить','Save'):t('Скачать и сохранить','Download and save'),async()=>{
    const payload={runtime,heap:Number(heap),proof:data.proof,confirm:'RUNTIME',install:!choice.installed};
    if(await run(t('Настройка Java…','Configuring Java…'),'serverRuntime',payload)){
      if(after)after();
      else if(form.isConnected)renderEditor();
    }
  });
}
