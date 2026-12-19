'use strict';
function modeTitle(name){
  return ['performance','balanced','quality','vanilla','custom'].includes(name)?name[0].toUpperCase()+name.slice(1):'';
}
function modeChoices(server){
  const legacy={};
  for(const key of ['PERFORMANCE','BALANCED','ULTRA_DISTANCE','LOCAL'])legacy[key]='BAT · '+modes[key];
  const title=modeTitle(server.tuning?.name);
  if(!title)return legacy;
  return {TUNED:title,TUNED_LOCAL:title+serverText(' · локально',' · local'),...legacy};
}
function modeDetails(name){
  const t=serverText;
  return ({
    performance:['bolt',t('Много игроков','Busy servers'),
      t('Меньше чанков загружается и обрабатывается за тик. Это помогает удерживать TPS.','Fewer chunks to load and tick can help maintain TPS.'),
      t('Дальние мобы и фермы могут перестать работать.','Distant mobs and farms may stop ticking.')],
    balanced:['pulse',t('Игра с друзьями','Survival with friends'),
      t('Умеренная дальность оставляет запас для обычного выживания.','Moderate distances leave headroom for survival.'),
      t('При одновременной разведке новых территорий нагрузка возрастает.','Exploring new areas at the same time increases load.')],
    quality:['layers',t('Большие постройки','Large builds'),
      t('Больше местности в поле зрения. В пределах симуляции мобы продолжают двигаться.','More terrain in view. Mobs keep moving within simulation distance.'),
      t('Понадобится больше памяти и времени процессора на загрузку мира.','Loading the world uses more memory and CPU.')],
    vanilla:['globe',t('Техническая игра','Technical play'),
      t('Стандартная дальность и автоматический выбор сборщика мусора Java.','Default distances and automatic garbage collector selection.'),
      t('Моды и настройки ядра сохраняют своё влияние на механики.','Mods and server software still affect gameplay.')],
    custom:['settings',t('Свои значения','Manual settings'),
      t('Задайте собственные лимиты, параметры памяти и аргументы JVM.','Set custom limits, heap size and JVM flags.'),
      t('Слишком высокие значения могут вызвать задержки или помешать запуску.','High limits may cause lag or prevent startup.')]
  })[name];
}
function modeLabel(key){
  const ru={...profileLabels,Heap:'Лимит памяти, ГиБ',Min:'Стартовая память, ГиБ',Gc:'Сборщик мусора',Entity:'Дальность передачи сущностей, %',Flags:'Дополнительные аргументы JVM'};
  const en={View:'View distance, chunks',Sim:'Simulation distance, chunks',Heap:'Memory limit, GiB',Min:'Initial heap, GiB',Gc:'Garbage collector',Entity:'Entity broadcast range, %',Flags:'Extra JVM flags',Cpu:'Logical processors for Java',Lod:'LOD distance, chunks',Threads:'Distant Horizons threads',Ratio:'Thread running time ratio',Rate:'Generation requests',Speed:'Per player limit, KB/s',Total:'Total limit, KB/s'};
  return serverText(ru[key],en[key]);
}
function modeValue(key,value){
  if(key==='Gc')return ({default:serverText('Авто','Auto'),g1:'G1',zgc:'ZGC'})[value];
  if(key==='Min'&&String(value)==='0')return serverText('512 МиБ','512 MiB');
  if(key==='Cpu'&&String(value)==='0')return serverText('Авто','Auto');
  return value===''?'—':value;
}
function modeMeter(key,radius){
  const t=serverText;
  const rank=radius<=5?1:radius<=8?2:radius<=10?3:radius<=14?4:5;
  const label=t(['','Низкая','Умеренная','Средняя','Высокая','Очень высокая'],['','Low','Moderate','Medium','High','Very high'])[rank];
  return `<span class="cp-load" title="${key} · ${label}" aria-label="${key} · ${label}">${key}<span>${Array.from({length:5},(_,i)=>`<i class="${i<rank?'lit':''}"></i>`).join('')}</span></span>`;
}
function modeCard(name,values){
  const [symbol,scenario]=modeDetails(name);
  return `<button type="button" class="cp-mode-card" data-preset="${name}" aria-pressed="false">
    <span class="cp-mode-symbol">${icon(symbol,20)}${name==='balanced'?`<small>${serverText('Рекомендуем','Recommended')}</small>`:''}</span>
    <strong>${modeTitle(name)}</strong><span>${scenario}</span>
    <span class="cp-loads">${modeMeter('CPU',values.Sim??values.View)}${modeMeter('RAM',values.View)}</span>
  </button>`;
}
function modeControls(info){
  const t=serverText;
  return Object.entries(info.fields).map(([key,range])=>{
    const v=info.current[key];
    let input,help='';
    if(key==='Gc')input=`<select name="Gc">${options(Object.fromEntries(range.map(item=>[item,modeValue('Gc',item)])),v)}</select>`;
    else if(key==='Flags'){
      input=`<input name="Flags" value="${esc(v)}" maxlength="256" placeholder="-XX:+DisableExplicitGC" autocomplete="off" spellcheck="false">`;
      help=t('Через пробел. Доступны ','Separate with spaces. Allowed ')+
        '-XX:+AlwaysPreTouch, -XX:+DisableExplicitGC. '+t('Только для G1 ','Only with G1 ')+
        '-XX:+ParallelRefProcEnabled, -XX:+UseStringDeduplication, -XX:MaxGCPauseMillis=50…1000.';
    }else{
      input=`<input name="${key}" type="number" step="${key==='Ratio'?'0.01':'1'}" min="${range[0]}" max="${range[1]}" value="${esc(v)}" required>`;
      if(key==='Min')help=t('0 = 512 МиБ','0 = 512 MiB');
      if(key==='Cpu'&&range[0]===0)help=t('0 = авто','0 = auto');
    }
    return `<label class="stack cp-mode-field ${key==='Flags'?'wide':''}">${modeLabel(key)}${input}${help?`<small>${help}</small>`:''}</label>`;
  }).join('');
}
function modeDiff(info,next){
  return Object.keys(info.fields).sort((a,b)=>Number(String(next[a])===String(info.current[a]))-Number(String(next[b])===String(info.current[b]))).map(key=>{
    const old=modeValue(key,info.current[key]),value=modeValue(key,next[key]);
    const same=String(old)===String(value);
    return `<div class="cp-mode-change ${same?'same':''}"><span>${esc(modeLabel(key))}</span><span>${same?'':`<s>${esc(old)}</s>${icon('right',13)}`}<b>${esc(value)}</b></span></div>`;
  }).join('');
}

async function renderPerformance(header){
  const t=serverText;
  const profile=st.legacy?(selected==='LOCAL'?'BALANCED':selected==='TUNED_LOCAL'?'TUNED':selected):'MANAGED';
  $('#page').innerHTML=header+`<section class="cp-performance" aria-live="polite">
    <div class="cp-mode-picker" aria-label="${t('Проверка ресурсов…','Reading resources…')}">${'<div class="cp-mode-skeleton"></div>'.repeat(5)}</div></section>`;
  const host=$('.cp-performance');
  try{
    const info=await request('modeInfo',{profile});
    if(!host.isConnected)return;
    const {hardware:h,presets}=info;
    const original=modeTitle(info.active)?info.active:'custom';
    const current=modeTitle(info.active)||(st.legacy?modeChoices(st)[profile]:t('Свои значения','Manual settings'));
    const units=t('ГиБ','GiB');
    host.innerHTML=`<div class="cp-mode-current">
        <strong>${esc(st.core)} ${esc(st.version)} · Java ${esc(st.major)}</strong>
        <span>${h.cores} CPU · ${h.free} ${t('из','of')} ${h.ram} ${units} ${t('свободно','free')}</span>
        <span>${t('Сейчас','Current')} <b>${esc(current)}</b></span>
      </div>
      <form class="cp-mode-form" id="editor">
        <input type="hidden" name="preset" value="${original}">
        <div class="cp-mode-picker">${Object.entries(presets).map(([name,v])=>modeCard(name,v)).join('')}</div>
        <p class="cp-mode-hint">${t('Относительная нагрузка CPU по радиусу симуляции, RAM по дальности загрузки. На старых версиях обе оценки учитывают прорисовку.','Relative CPU load by simulation distance and RAM by view distance. Older versions use view distance for both.') }
        ${info.limited?t('Дальность адаптирована к ресурсам сервера.','Distances are scaled to the server budget.'):''}</p>
        <article class="card">
          <div class="cp-mode-details"></div>
          <fieldset class="cp-mode-custom" hidden disabled>${modeControls(info)}</fieldset>
          <div class="cp-mode-summary">
            <h2>${t('При следующем запуске','On next launch')}</h2>
            <div class="cp-mode-diff" aria-live="polite"></div>
          </div>
          <div class="cp-mode-notice"></div>
          <div class="actions">
            <label class="cp-mode-backup"><input type="checkbox" id="mode-backup">${t('Создать ZIP-копию сервера','Back up server to ZIP')}</label>
            ${btn('discard',t('Сбросить','Reset'))}<button class="primary" data-rule="off">${icon('save',16)}${t('Применить','Apply')}</button>
          </div>
        </article>
      </form>`;
    const form=host.querySelector('form');
    form.modeInfo=info;
    const picker=form.querySelector('.cp-mode-picker'),custom=form.querySelector('fieldset');
    function preview(){
      const name=form.elements.preset.value;
      const next=name==='custom'?readCustomValues(form):presets[name];
      form.querySelector('.cp-mode-diff').innerHTML=modeDiff(info,next);
      if(name==='custom')picker.querySelector('[data-preset=custom] .cp-loads').innerHTML=modeMeter('CPU',next.Sim??next.View)+modeMeter('RAM',next.View);
      const issues=[];
      if(st.running)issues.push(t('Остановите сервер перед применением.','Stop the server before applying.'));
      if(Number(next.Heap)+(st.legacy?3:1)>h.free)issues.push(t('Перед запуском проверьте свободную память.','Check available memory before launch.'));
      if(Number(next.Cpu)>h.cores)issues.push(t('Число процессоров Java превышает число логических процессоров.','The Java processor count exceeds the hardware thread count.'));
      if(next.Entity<100)issues.push(t('Дальние сущности могут исчезать из поля зрения раньше.','Distant entities may disappear from view sooner.'));
      form.querySelector('.cp-mode-notice').innerHTML=issues.length?note(issues.join(' '),'warn'):'';
    }
    function choose(name){
      form.elements.preset.value=name;
      for(const button of picker.querySelectorAll('button'))button.setAttribute('aria-pressed',String(button.dataset.preset===name));
      custom.disabled=custom.hidden=name!=='custom';
      const [,scenario,plus,minus]=modeDetails(name);
      form.querySelector('.cp-mode-details').innerHTML=`<div><h2>${modeTitle(name)}</h2><span>${scenario}</span></div>
        <p>${icon('check',16)}${plus}</p><p>${icon('warning',16)}${minus}</p>`;
      preview();
    }
    for(const button of picker.querySelectorAll('button'))button.onclick=()=>choose(button.dataset.preset);
    custom.oninput=preview;
    choose(original);
    before=editorValues();
  }catch(e){
    if(host.isConnected)host.innerHTML=card(t('Режим запуска','Launch mode'),note(e.message,'warn'),btn('discard',t('Повторить','Retry'),'refresh','soft','free'));
  }
  rules();
}
function readCustomValues(form){
  return Object.fromEntries([...form.querySelectorAll('fieldset [name]')].map(input=>[input.name,input.value]));
}
function savePerformance(after){
  const form=$('#editor'),t=serverText,info=form.modeInfo,name=form.elements.preset.value;
  const backup=$('#mode-backup').checked,values=name==='custom'?readCustomValues(form):{};
  const local=['LOCAL','TUNED_LOCAL'].includes(selected);
  const title=t('Применить режим ','Apply mode ')+modeTitle(name)+'?';
  const notice=[
    t('Параметры изменятся со следующего запуска. Прежние значения сохранятся в backups.','Changes take effect on next start. Previous settings are saved in backups.'),
    st.legacy?t('Профили BAT сохранятся без изменений.','BAT profiles stay unchanged.'):'',
    backup?t('Сначала будет создан полный архив сервера.','A server backup will be created first.'):''
  ].filter(Boolean).join(' ');
  ask(title,notice,t('Применить','Apply'),async()=>{
    if(!form.isConnected)return;
    if(await run(t('Сохранение режима…','Saving mode…'),'modeSave',{name,profile:info.profile,confirm:'MODE',proof:info.proof,values,backup})){
      if(st.legacy){
        selected=local?'TUNED_LOCAL':'TUNED';
        localStorage.setItem('craft.mode.'+activeId,selected);
      }
      before=editorValues();
      if(after)after();
      else if(form.isConnected)renderEditor();
    }
  });
}