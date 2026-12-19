(()=>{
'use strict';
let revision=0;
const methods={playit:'Playit.gg',direct:'Прямой адрес',nat:'NAT-PMP',ngrok:'ngrok TCP',frp:'FRP',ssh:'SSH через VPS',external:'Localtonet и другие'};
const help={
 playit:'Игрокам нужен только Minecraft. Установите агент, привяжите его к аккаунту Playit и в кабинете создайте один игровой туннель. Отдельные регионы и адреса могут быть платными.',
 direct:'Настройте на роутере перенаправление игрового порта на LAN-адрес этого ПК. Для IPv6 разрешите только игровой порт в брандмауэре. Для домена добавьте A или AAAA. Проверяйте доступность после запуска сервера.',
 nat:'Нужен роутер с NAT-PMP и публичный IPv4. Открывается один игровой порт на ограниченный срок. При остановке отправляется запрос на снятие перенаправления.',
 ngrok:'TCP для Java. Нужен аккаунт ngrok с доступом к TCP, возможна проверка карты или платный тариф. Возьмите токен в кабинете.',
 ssh:'Нужен VPS с настроенным ключом OpenSSH, записью known_hosts и GatewayPorts clientspecified. Разрешите игровой порт в брандмауэре VPS.',
 frp:'Нужен VPS с сервером frps и токеном. Для игроков доступ прозрачен по TCP или UDP. Укажите адрес VPS и оба порта.',
 external:'Для Localtonet или собственного прокси настройте TCP или UDP в кабинете провайдера и укажите полученный адрес. Возможны регистрация и оплата. Агентом этого сервиса нужно управлять отдельно.'
};
const plans={
  playit:['Бесплатно и Premium','Аккаунт Playit','Нет','Да','TCP или UDP','Регионы и адреса зависят от тарифа. Уточните лимит трафика в кабинете.'],
  direct:['По тарифу провайдера','У провайдера','IPv4 или глобальный IPv6','Только через IPv6','TCP или UDP','Для IPv4 при NAT перенаправьте порт. UPnP вручную на роутере. В панели автоматизирован только NAT-PMP. Скорость зависит от исходящего канала.'],
  nat:['Без доплаты за протокол','Нет','Публичный IPv4','Нет','TCP или UDP','Скорость зависит от провайдера. Срок аренды задаёт маршрутизатор.'],
  ngrok:['Бесплатно и платно','Аккаунт и карта для бесплатного TCP','Нет','Да','Только TCP','Бесплатно до 1 ГБ исходящего трафика и 5 000 TCP-подключений в месяц. После перезапуска адрес может измениться.'],
  frp:['Бесплатное ПО и свой VPS','Доступ к VPS','Только на VPS','Да','TCP или UDP','Скорость и трафик ограничены тарифом VPS и исходящим каналом.'],
  ssh:['OpenSSH и свой VPS','Доступ к VPS','Только на VPS','Да','Только TCP','Лимиты VPS и домашнего канала. Сначала подтвердите ключ хоста SSH отдельно.'],
  external:['Бесплатно и платно','Аккаунт у провайдера','Нет','Да','TCP или UDP','Localtonet Free даёт 1 ГБ за 30 дней и 30 минут на запуск TCP или UDP. У стороннего прокси свои ограничения.']
};
const methodInfo=method=>{
  const [price,account,ip,nat,protocol,limits]=plans[method];
  return '<dl class="net-plan">'+[['Стоимость',price],['Регистрация',account],['Белый IP',ip],['За CGNAT',nat],['Протокол',protocol],['ПО для игроков','Только Minecraft']].map(([label,value])=>'<div><dt>'+esc(label)+'</dt><dd>'+esc(value)+'</dd></div>').join('')+'</dl><p>'+esc(limits)+'</p>';
};
const wanHints={
  shared:'WAN в диапазоне 100.64.0.0/10. Вероятен CGNAT. Используйте туннель или глобальный IPv6.',
  private:'У роутера частный WAN. Возможен двойной NAT. Проверьте вышестоящий маршрутизатор или выберите туннель.',
  different:'WAN и внешний IPv4 различаются. Возможен CGNAT или двойной NAT. Перепроверьте адрес у провайдера.',
  match:'WAN совпал с внешним IPv4. После настройки проверьте доступ извне.'
};
const address=(ip,port)=>ip?(ip.includes(':')?'['+ip+']':ip)+':'+port:'';
const field=(key,label,value='',type='text')=>`<label class="stack">${esc(label)}<input name="${key}" type="${type}" autocomplete="off" maxlength="512" value="${esc(value)}"></label>`;
const action=(id,label,style='',ico='')=>`<button type="button" class="${style}" data-network="${id}">${ico?icon(ico,16):''}${esc(label)}</button>`;
window.renderNetwork=async box=>{
  const id=++revision,sid=activeId;
  if(st.legacy)renderExtra(box);else renderManaged(box);
  if(['Fabric','Paper','Purpur','Pufferfish','Spigot','Folia','Leaves'].includes(st.core))window.crossplay?.(box);
  const el=document.createElement('section');el.className='cp-net';box.prepend(el);
  el.innerHTML='<div class="splash"><i class="spinner"></i>Проверка локальных адресов…</div>';
  const valid=()=>id===revision&&el.isConnected&&sid===activeId;
  let d;
  try{d=await request('netStatus',{check:true})}catch(e){if(valid())el.innerHTML=note(e.message,'warn');return}
  if(!valid())return;
  const cfg=d.cfg,offline=['false','off','0'].includes(st.props['online-mode'])||(st.core==='PocketMine-MP'&&['false','off','0'].includes(st.props['xbox-auth'])),udp=d.protocol==='udp';
  const publicAddresses=()=>d.candidates||[];
  el.innerHTML='<div class="facts" id="netFacts"></div>'+
    card('Проверка подключения',`<div class="body">
      <div id="netCheck" role="status" aria-live="polite"></div>
      <div id="netLive"></div>
      ${d.addresses?.length?'<details><summary>Адреса сетевых адаптеров</summary><div class="rows">'+d.addresses.map(n=>'<div><span>'+esc(n.name)+'</span><strong>'+esc(n.ip)+'</strong></div>').join('')+'</div></details>':''}
      <div class="row wrap">${action('public','Мой публичный IP','soft','globe')}
      ${!st.legacy&&!d.restricted&&st.core!=='Bedrock'?action('bind',d.localOnly?'Разрешить LAN':'Java только на этом ПК') :''}</div></div>`,action('reload','Проверить подключение','soft','refresh'))+
    card('Подключение игроков',`<div class="body">${offline?note('Проверка аккаунтов отключена. В интернете возможна подмена имени, включая имя оператора. Включите online-mode перед публикацией.','warn'):''}
    <div class="cp-tiles cp-netmethods">${Object.entries(methods).filter(([k])=>!udp||!['ngrok','ssh'].includes(k)).map(([k,v])=>action(k,v,'soft',k==='playit'?'bolt':k==='direct'?'globe':'tower')).join('')}</div>
    <form id="netForm"></form></div>`)+card('Журнал сети','<pre id="netEvents" class="report"></pre>');
  let method=Object.hasOwn(methods,cfg.method)?cfg.method:'playit';
  if(udp&&['ngrok','ssh'].includes(method))method='playit';
  const live=()=>{
    const ips=publicAddresses(),game=d.game||{};
    const ready=game.state==='ready';
    const portState=ready?'Слушает':game.state==='conflict'?'Конфликт':d.bound.length?'Занят':'Свободен';
    const recommend=st.legacy||d.localOnly||!d.local||d.route!=='match'?'Playit.gg':'Прямой адрес';
    el.querySelector('#netFacts').innerHTML=facts([['Локальный IP',d.local||d.target],[d.protocol.toUpperCase()+' '+d.port,portState],['Брандмауэр',({on:'Включён',off:'Выключен'})[d.firewall]||'Нет данных'],['Рекомендуем',recommend]]);
    const report=el.querySelector('#netCheck');
    report.dataset.state=game.state||'unknown';
    const details=[game.version,ready?game.elapsed+' мс':'',game.time].filter(Boolean).join(' · ');
    const message=game.message||'Нет данных. Запустите проверку.';
    if(report.dataset.message!==message||report.dataset.time!==game.time){
      report.dataset.message=message;report.dataset.time=game.time;
      report.innerHTML='<div><strong>'+esc(message)+'</strong><p>'+esc(details)+'</p></div><small>Проверка на этом ПК. Для проверки через интернет выберите «Извне» рядом с адресом.</small>';
    }
    const route=d.live?.message||(d.service?'Подключение…':cfg.method==='direct'?'Прямой адрес':cfg.method==='external'?'Внешний агент управляется отдельно':'Туннель выключен');
    const hint=wanHints[d.route];
    const currentHTML=`<div class="cp-live">${icon('tower')}<div><strong>${esc(route)}</strong><p>${esc([d.public?.v4,d.public?.v6,d.public?.date].filter(Boolean).join(' · ')||'Публичный IP запрашивается с вашего согласия.')}</p></div></div>`+(hint?note(hint,d.route==='match'?'':'warn'):'')+
      (cfg.method==='direct'&&d.running&&d.public?.v6&&!d.ipv6?note('Публичный IPv6 не подтверждён для процесса сервера. Проверьте адрес и порт IPv6.','warn'):'')+
      ips.map((ip,index)=>`<div class="row wrap cp-select"><strong class="filepath grow">${esc(ip)}</strong>${btn('copy','Скопировать адрес','copy','soft','',`data-text="${esc(ip)}"`)}${action('probe'+index,'Извне')}</div>`).join('');
    const display=el.querySelector('#netLive');
    if(display.dataset.current!==currentHTML){display.innerHTML=currentHTML;display.dataset.current=currentHTML}
    el.querySelector('#netEvents').textContent=d.events?.slice().reverse().join('\n')||'Событий пока нет';
  };
  const form=el.querySelector('#netForm');
  const draw=()=>{
    for(const button of el.querySelectorAll('.cp-netmethods button'))button.setAttribute('aria-pressed',String(button.dataset.network===method));
    const agent=['playit','ngrok','frp','ssh'].includes(method),vps=['frp','ssh'].includes(method),manual=['direct','external'].includes(method);
    const remote=cfg.port?cfg.remote:d.port;
    form.innerHTML=`<h3>${methods[method]}</h3><p>${help[method]}</p>
      ${methodInfo(method)}
      ${udp&&method==='playit'?note('Bedrock требует UDP. ngrok TCP и обратный SSH подходят только для Java.') :''}
      ${agent&&method==='ssh'&&!d.installed.ssh?note('Установите «Клиент OpenSSH» через дополнительные компоненты Windows.','warn'):''}
      <p class="filepath">${d.protocol.toUpperCase()} · ${esc(address(d.target,d.port))}${d.local?' · LAN '+esc(address(d.local,d.port)):''}</p>
      ${d.localOnly&&['nat','direct'].includes(method)&&!st.legacy?note('Сервер слушает только локальный адрес. Для прямого доступа сначала разрешите LAN и перезапустите сервер.','warn'):''}
      ${st.legacy&&['direct','nat'].includes(method)?note('Исходный сервер слушает адрес Radmin или localhost. Для него рекомендуется туннель Playit.','warn'):''}
      <div class="row wrap">${agent&&method!=='ssh'&&!d.installed[method]?action('install','Установить агент','soft','download'):''}
      ${method==='playit'?action('link',d.known.playit?'Перепривязать':'Привязать аккаунт','soft','link')+action('finish','Я подтвердил привязку')+action('site','Кабинет Playit')+action('route','Адрес туннеля'):''}
      ${method==='external'?action('externalSite','Localtonet'):''}${method==='ngrok'?action('ngrokSite','Кабинет ngrok'):''}
      ${d.known[method]?action('forget','Удалить ключ'):''}</div>
      <div class="fields">
      ${vps?field('gateway','Домен или IPv4 VPS',cfg.gateway)+field('control','Порт управления',cfg.method===method?cfg.control:method==='frp'?7000:22,'number'):''}
      ${method==='ssh'?field('login','Пользователь SSH',cfg.login):''}
      ${['ngrok','frp'].includes(method)?field('credential',d.known[method]?'Новый токен · необязательно':'Токен','','password'):''}
      ${manual||vps||method==='nat'?field('domain','Домен для игроков',cfg.domain)+field('remote','Публичный порт',remote,'number'):''}
      ${method==='direct'?field('wan','WAN IPv4 из роутера',cfg.wan):''}</div>
      ${method==='direct'?`<details><summary>Динамический DNS · DuckDNS</summary><p>Бесплатная учётная запись DuckDNS привязывает домен к IPv4. Для Java TCP и Bedrock UDP нужен публичный адрес. DDNS не обходит CGNAT и не передаёт игровой трафик. Впишите домен для игроков, сохраните настройки и обновите запись.</p><div class="fields">${field('duck','Имя без .duckdns.org',cfg.duck)+field('ddns',d.known.duck?'Обновить токен':'Токен','','password')}</div><div class="row wrap">${action('ddns','Обновить IPv4')+action('duckSite','DuckDNS')+action('forgetDuck','Удалить ключ')}</div></details>`:''}
      ${!manual?`<label class="field toggle"><span>Включать вместе с сервером</span><input type="checkbox" name="auto" ${method===cfg.method&&cfg.auto?'checked':''}></label>`:''}
      <div class="row wrap">${!d.service?action('save','Сохранить параметры','soft','save'):''}
      ${d.service?action('stop','Отключить','danger','stop'):!manual?action('start',method==='nat'?'Открыть игровой порт':'Подключить','primary','play'):''}</div>`;
  };
  form.onsubmit=e=>e.preventDefault();
  live();draw();
  let busy=false;
  async function send(op,args={},callback){
    if(!valid()||busy)return;
    const button=el.querySelector('[data-network=reload]');
    if(op==='netStatus'){button.disabled=true;button.textContent='Проверяю…'}
    busy=true;form.setAttribute('aria-busy','true');
    try{
      const answer=await request(op,args);
      if(!valid())return;
      if(callback)return await callback(answer);
      if(typeof answer==='string')toast(answer);
      await window.renderNetwork(box);
    }catch(e){toast(e.message,true)}
    finally{busy=false;form.removeAttribute('aria-busy');if(op==='netStatus'){button.disabled=false;button.innerHTML=icon('refresh',16)+'Проверить подключение'}}
  }
  el.onclick=e=>{
    const a=e.target.closest('[data-network]')?.dataset.network;
    if(!a||busy||!valid())return;
    if(Object.hasOwn(methods,a)){method=a;draw();return}
    const confirm=(msg,op,code,payload={},fn)=>ask('Подтвердите действие',msg,'Продолжить',()=>send(op,{...payload,confirm:code},fn),true);
    if(a==='reload')return send('netStatus',{check:true},next=>{const diff=next.service!==d.service;d=next;lastProbe=Date.now();live();if(diff)draw()});
    if(a==='public')return confirm('Запросить публичный IPv4 и IPv6 через ipify? Сервис увидит ваш адрес.','netPublic','IP',{},async()=>{const next=await request('netStatus',{check:true});if(valid()){d=next;live()}});
    if(a.startsWith('probe')){const ip=publicAddresses()[Number(a.slice(5))];return confirm('Передать игровой адрес '+ip+' сервису mcsrvstat.us для проверки извне?','netProbe','CHECK',{address:ip})}
    if(a==='bind')return confirm(d.localOnly?'При следующем запуске игровой порт Java будет слушать все интерфейсы. Правила брандмауэра останутся прежними.':'Игровой порт Java будет доступен только на этом ПК. Автозапуск туннеля в панели выключится. Отдельные службы, включая Geyser и внешние туннели, сохранят свои настройки.','netBind',d.localOnly?'LAN':'LOCAL');
    if(a==='install')return confirm('Скачать официальный агент '+methods[method]+' и проверить его перед установкой?','netInstall','DOWNLOAD',{method});
    if(a==='link')return confirm('Создать привязку Playit и открыть браузер для подтверждения?','netClaim','LINK',{},r=>request('projectSite',{url:r.url}));
    if(a==='finish')return send('netClaim',{confirm:'FINISH'});
    if(a==='route')return send('netAgentInfo',{},r=>modal('Адрес Playit','<p>'+esc(r.address)+'</p>',btn('copy','Скопировать адрес','copy','primary','',`data-text="${esc(r.address)}"`)));
    if(a==='stop')return send('netControl',{confirm:'STOP'});
    if(a==='ddns')return confirm('Обновить запись DuckDNS текущим IPv4?','netMap','DDNS');
    if(a==='forget'||a==='forgetDuck')return confirm('Удалить сохранённый ключ из приложения?','netControl','FORGET',{method:a==='forgetDuck'?'duck':method});
    const links={site:'https://playit.gg/',ngrokSite:'https://dashboard.ngrok.com/',duckSite:'https://www.duckdns.org/',externalSite:'https://localtonet.com/'};
    if(Object.hasOwn(links,a))return send('projectSite',{url:links[a]},()=>{});
    if(a==='save'||a==='start'){
      const v={method,remote:d.port,control:22,...Object.fromEntries(new FormData(form)),auto:!!form.elements.auto?.checked};
      const risk=offline?' Проверка аккаунтов выключена. Любой, кто знает ник оператора, может войти под его именем.':'';
      const msg=`${methods[method]} · ${d.protocol.toUpperCase()} ${d.port}. ${a==='start'||v.auto?'Игровой сервер станет доступен из интернета. Не публикуйте административные службы.':'Сохранить настройки на этом компьютере?'}${v.auto?' Автозапуск будет включён.':''}${risk}`;
      ask('Подтвердите подключение',msg,'Подтвердить',()=>send('netSave',{...v,offline:offline?'RISK':'',confirm:v.auto?'AUTO':''},async()=>{
        if(a==='start')await request('netControl',{method,confirm:'PUBLIC'});
        await window.renderNetwork(box);
      }),a==='start'||v.auto,offline&&(v.auto||a==='start')?'RISK':'');
    }
  };
  async function watch(){
    if(!valid())return;
    if(!busy&&!document.hidden)try{
      const check=Date.now()-lastProbe>=30000;
      const next=await request('netStatus',{check});
      if(valid()&&!busy){
        const diff=next.service!==d.service;
        if(!next.game&&next.running===d.running)next.game=d.game;
        d=next;if(diff)lastProbe=0;
        if(check)lastProbe=Date.now();
        live();if(diff)draw();
      }
    }catch{if(valid())el.querySelector('#netCheck').textContent='Статус недоступен. Повторите проверку.'}
    if(valid())setTimeout(watch,d.service?5500:30000);
  }
  let lastProbe=Date.now();
  setTimeout(watch,d.service?3000:30000);
};
})();
