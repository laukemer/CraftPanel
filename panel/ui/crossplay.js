(()=>{
'use strict';
window.crossplay=box=>{
  if(!['Fabric','Paper','Purpur','Spigot'].includes(st.core))return;
  const sid=activeId,locked=st.props['online-mode']!=='true'||st.major<21;
  const tip=st.core==='Fabric'?'Нужны поддерживаемый Fabric Loader и серверные моды, которые не требуют установки у игроков.':'Для старых версий потребуется совместимый ViaVersion.';
  const notice='Bedrock получит собственный адрес в LAN даже при локальном режиме Java. При действующем пробросе портов или туннеле сервер может стать доступным из интернета.';
  const folder=st.core==='Fabric'?cat.inventory.mods:cat.inventory.plugins;
  const exists=folder.some(name=>/^(geyser|floodgate).*\.jar(\.disabled)?$/i.test(name));
  const section=document.createElement('section');
  section.innerHTML=card('Java + Bedrock',`<div class="body">
    <p>Geyser соединяет два издания игры. Floodgate разрешает вход с учётной записью Bedrock. ${tip}</p>
    ${note(notice,'warn')}
    ${exists?'<p>Найдены файлы Geyser или Floodgate. Проверьте конфигурацию и журнал при запуске. Храните key.pem в секрете.</p>':locked?'<p>Для установки нужны Java 21 или новее и включённый online-mode.</p>':'<div class="row wrap"><button type="button" class="soft" data-crossplay="check">'+icon('search',16)+' Проверить совместимость</button></div>'}
    <div class="cp-net cp-tight" data-crossplay-result hidden></div></div>`,
    '<button type="button" data-crossplay="docs" class="text">Инструкция Geyser '+icon('link',15)+'</button>');
  box.append(section);
  const title='Установить Geyser и Floodgate';
  const valid=()=>sid===activeId&&section.isConnected;
  const result=section.querySelector('[data-crossplay-result]');
  section.onclick=async e=>{
    const button=e.target.closest('button[data-crossplay]');
    if(!button||!valid()||task)return;
    try{
      if(button.dataset.crossplay==='docs'){
        await request('projectSite',{url:'https://geysermc.org/wiki/geyser/setup/'});
        return;
      }
      button.disabled=true;
      result.hidden=false;
      result.innerHTML='<div class="row"><i class="spinner"></i>Проверка GeyserMC и Modrinth…</div>';
      const plan=await request('crossplayCheck');
      if(!valid())return;
      if(!plan.addresses.length)throw Error('Для NetherNet подключите этот ПК к локальной сети с частным IPv4.');
      result.innerHTML=`<strong>${esc(plan.files.join(' · '))}</strong>
        <p>Протокол Java Edition ${esc(plan.java)}. ${plan.beta?'Geyser помечен как бета-версия. ':''}Для установки остановите сервер.</p>
        <div class="fields">
          <label class="stack">Адрес LAN<select id="bedrockAddress">${options(Object.fromEntries(plan.addresses.map(ip=>[ip,ip])))}</select></label>
          <label class="stack">Порт Bedrock · TCP и UDP<input id="bedrockPort" type="number" min="1024" max="65535" required value="19132"></label>
        </div><div class="row wrap"><button type="button" id="bedrockInstall" data-rule="off" class="primary">${icon('download',16)} Настроить Bedrock</button></div>`;
      rules();
      result.querySelector('#bedrockInstall').onclick=()=>{
        if(!valid()||task||!$('#bedrockPort').reportValidity())return;
        const address=$('#bedrockAddress').value,port=$('#bedrockPort').valueAsNumber;
        const msg=`${st.title} · ${plan.files.join(', ')}. ${plan.beta?'Включая бета-версию Geyser. ':''}После запуска будет открыт игровой порт ${address}:${port} по TCP и UDP. ${notice} Правила брандмауэра и роутера останутся прежними.`;
        ask(title+'?',msg,'Установить',async()=>{
          if(valid()&&await run('Установка Geyser и Floodgate…','crossplayInstall',{confirm:'BEDROCK_LAN',address,port,proof:plan.proof},true)){
            if(valid()){
              button.hidden=true;
              result.innerHTML=note(`Адрес Bedrock после запуска — ${address}:${port}. Конфигурация — ${plan.config}. Храните key.pem в секрете.`);
              try{const updated=await request('catalog');if(valid())cat=updated}catch(err){toast(err.message,true)}
            }
          }
        },true);
      };
    }catch(err){
      if(valid()){result.hidden=false;result.innerHTML=note(err.message,'warn')}
    }finally{button.disabled=false}
  };
};
})();
