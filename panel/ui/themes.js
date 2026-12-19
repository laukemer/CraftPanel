(()=>{
'use strict';
const kinds={all:'Все',surv:'Выживание',game:'Мини-игры',world:'Тематика',hub:'Лобби',own:'Мои шаблоны'};
const terrain={'surv-classic':1,'surv-one':9,'surv-sky':8,'surv-hard':10,'surv-chaos':12};
const button=(act,text,symbol,cls='soft',data='')=>`<button type="button" class="${cls}" data-th="${act}" data-recipe="${esc(data)}" aria-label="${esc(text)}" title="${esc(text)}">${icon(symbol,16)}${cls==='ico'?'':esc(text)}</button>`;
const palette={
  stone_bricks:'#858999',mossy_stone_bricks:'#888e77',cut_copper:'#de8d5b',white_concrete:'#f9eae2',light_blue_stained_glass:'#75cbe3',sea_lantern:'#b9ffef',
  deepslate_tiles:'#444056',cyan_concrete:'#26acc7',ochre_froglight:'#ffe2a0',grass_block:'#86c65a',oak_log:'#80604d',oak_leaves:'#6aac4f',
  polished_andesite:'#90929b',red_concrete:'#c34037',cherry_leaves:'#ffb2d8',spruce_planks:'#ad7b50',dark_oak_log:'#654b35',white_wool:'#fff5da',
  snow_block:'#e4faff',packed_ice:'#9acbff',spruce_leaves:'#457975',purpur_block:'#ca9ada',quartz_block:'#f5e1f1',amethyst_block:'#a384f8',
  deepslate_bricks:'#615c6e',tuff_bricks:'#818b78',glowstone:'#ffd05e',tinted_glass:'#586889',iron_block:'#bfcae4',blue_stained_glass:'#4b61b1',
  smooth_quartz:'#f5f2df',sandstone:'#e9c987',smooth_stone:'#c5c6ce',bedrock:'#333744',coal_ore:'#78768a',spruce_log:'#8f6650',red_wool:'#bc434d',oak_planks:'#cb996d'
};
const skies=[['#374a86','#ffb46f'],['#17619d','#99eded'],['#413876','#f9aeaa'],['#286b95','#dcfbaa'],['#955779','#ffd1bd'],['#225796','#ffde99']];
function preview(canvas,r){
  if(!r.plan){drawTerrain(canvas,terrain[r.id]??0);return}
  // Project the exact planned lobby cuboids. Draw individual exposed block faces.
  canvas.width=440;canvas.height=188;
  const g=canvas.getContext('2d'),[sky,haze]=skies[r.index%skies.length];
  const grad=g.createLinearGradient(0,0,0,172);
  grad.addColorStop(0,sky);grad.addColorStop(1,haze);g.fillStyle=grad;g.fillRect(0,0,440,188);
  g.fillStyle='#ffefbc';g.fillRect(r.index%2?54:336,29,25,25);
  let seed=r.index+19;
  const random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
  g.fillStyle='#ffffff35';
  for(let i=0;i<16;i++){
    const x=Math.floor(random()*426),y=Math.floor(random()*140);
    g.fillRect(x,y,54,4);g.fillRect(x+10,y-4,17,4);
  }
  for(let d=0;d<3;d++){
    g.fillStyle=['#35446b36','#333d693a','#27355248'][d];
    for(let i=0;i<440;i+=8){
      const h=98+d*28+Math.sin(i*.029+d*4+r.index)*16+Math.sin(i*.09)*6;
      g.fillRect(i,h+random()*11,8,90);
    }
  }
  const blocks=new Map(),key=(x,y,z)=>x+z*48+y*2304;
  for(const entry of r.plan){
    const p=entry.split(' '),[x0,y0,z0,x1,y1,z1]=p.map(Number);
    for(let y=y0;y<=y1;y++)for(let x=x0;x<=x1;x++)for(let z=z0;z<=z1;z++){
      blocks.set(key(x,y,z),{x,y,z,color:palette[p[6]]||'#6b667b'});
    }
  }
  const list=Array.from(blocks.values()).sort((a,b)=>(a.x+a.z+a.y)-(b.x+b.z+b.y));
  const ax=8,ay=3.1,h=7;
  function face(color,...points){
    g.beginPath();g.moveTo(points[0],points[1]);
    for(let n=2;n<points.length;n+=2)g.lineTo(points[n],points[n+1]);
    g.closePath();g.fillStyle=color;g.fill();g.strokeStyle=color;g.lineWidth=.55;g.stroke();
  }
  for(const {x,y,z,color} of list){
    const px=220+(x-z)*ax,py=104+(x+z)*ay-(y-300)*h;
    if(!blocks.has(key(x,y+1,z))){
      face(color,px,py-ay,px+ax,py,px,py+ay,px-ax,py);
      if(random()<.18){g.fillStyle='#1f29421a';g.fill()}
    }
    if(!blocks.has(key(x+1,y,z))){
      face(color,px+ax,py,px+ax,py+h,px,py+h+ay,px,py+ay);g.fillStyle='#20213868';g.fill();
    }
    if(!blocks.has(key(x,y,z+1))){
      face(color,px-ax,py,px-ax,py+h,px,py+h+ay,px,py+ay);g.fillStyle='#2021383d';g.fill();
    }
  }
}
function tile(r){
  const cfg=r.cfg,custom=r.kind==='own';
  const unit=r.generated?size(r.bytes)+' пакета':r.bytes+' Б профиля';
  const cover=r.generated?'Схема спавна из шаблона':'Иллюстрация профиля';
  const alt=esc(cover+' · '+cfg.name);
  return `<article class="card th-tile">
    <div class="th-art" title="${alt}"><canvas aria-label="${alt}"></canvas><span>${kinds[r.kind]}</span></div>
    <div class="th-body"><h2>${esc(cfg.name)}</h2><p>${esc(r.desc)}</p>
    <div class="th-meta">${esc(cfg.core)} · ${esc(cfg.version)} · ${cfg.heap} ГБ <span>${unit}</span></div></div>
    <div class="th-buttons">${button('choose','Выбрать','arrow','soft',r.id)}
      ${button('export','Экспорт ZIP','download','ico',r.id)}
      ${custom?button('remove','Удалить шаблон','trash','ico',r.id):''}</div></article>`;
}
let filter='all',query='';
window.renderThemes=async box=>{
  box.innerHTML='<div class="splash"><i class="spinner"></i>Загрузка шаблонов…</div>';
  let watcher;
  async function load(selected=''){
    const catalog=await request('themeList');
    if(!box.isConnected)return;
    const entries=catalog.entries;
    if(selected){filter=entries.find(x=>x.id===selected)?.kind||'all';query=''}
    box.innerHTML=`<div class="th-row"><label class="search">${icon('search',16)}<input type="search" id="th-query" value="${esc(query)}" placeholder="Название, механика или ядро" aria-label="Поиск шаблонов"></label>
      ${button('import','Импорт ZIP','upload')+button('save','Свой шаблон','plus','primary')}</div>
      <div class="th-tabs" aria-label="Категории">${Object.entries(kinds).map(([k,t])=>`<button data-th="filter" data-recipe="${k}">${t}<span>${entries.filter(x=>k==='all'||x.kind===k).length}</span></button>`).join('')}</div>
      ${catalog.invalid?note('Пропущено повреждённых шаблонов — '+catalog.invalid,'warn'):''}
      <div class="th-help"><span>Схемы спавна и иллюстрации. Размер указан без ядра, модов и мира.</span>${button('legacy','Классические шаблоны','layers')}</div>
      <div id="th-grid"></div>`;
    const grid=box.querySelector('#th-grid');
    function paint(){
      watcher?.disconnect();
      box.querySelectorAll('.th-tabs button').forEach(el=>el.setAttribute('aria-pressed',el.dataset.recipe===filter));
      const q=query.toLowerCase().trim();
      const shown=entries.filter(x=>(filter==='all'||filter===x.kind)&&[x.cfg.name,x.desc,x.cfg.core,x.cfg.version].join(' ').toLowerCase().includes(q));
      grid.innerHTML=shown.map(tile).join('')||empty(q?'Совпадений нет':'Создайте свой шаблон или импортируйте ZIP','layers');
      const canvases=[...grid.querySelectorAll('canvas')];
      watcher=new IntersectionObserver(seen=>seen.filter(p=>p.isIntersecting).forEach(({target})=>{
        watcher.unobserve(target);
        if(target.isConnected)preview(target,shown[canvases.indexOf(target)]);
      }),{rootMargin:'150px'});
      canvases.forEach(c=>watcher.observe(c));
    }
    box.querySelector('#th-query').oninput=e=>{query=e.target.value;paint()};
    paint();
    if(selected)grid.querySelector(`[data-recipe="${CSS.escape(selected)}"]`)?.scrollIntoView({block:'nearest'});
    box.onclick=async e=>{
      const b=e.target.closest('button[data-th]');
      if(!b||task)return;
      const {th,recipe}=b.dataset;
      const r=entries.find(x=>x.id===recipe);
      b.disabled=true;
      try{
        if(th==='legacy')return await chooseWay('templates');
        if(th==='filter'){filter=recipe;paint();return}
        if(th==='choose'){
          const join=r.kind==='game'?'Новый мир выделен под арену. Введите /trigger cp_join для входа в раунд. Инвентари на арене сбрасываются.':
            r.generated?'Спавн строится при первом запуске. Команда /trigger cp_menu показывает подсказки.':'Параметры будут доступны для проверки в мастере.';
          modal(r.cfg.name,`<div class="th-detail"><canvas aria-hidden="true"></canvas><p>${esc(r.desc)}</p>${note(join,r.kind==='game'?'warn':'')}<p>${esc(r.cfg.core)} ${esc(r.cfg.version)} · ${r.cfg.players} мест · ${r.cfg.heap} ГБ</p><p>Инструкция сохранится в CraftPanel-Guide.txt в папке сервера.</p></div>`,btn('agree','Настроить сервер','arrow','primary'),async()=>{
            $('#dialog').close();watcher?.disconnect();
            await chooseWay('install',{...r.cfg,theme:{id:r.id}});
          });
          preview($('#dialog canvas'),r);
        }else if(th==='export'){
          const exportPath=await request('pickExport');if(!exportPath)return;
          const file=await request('themeExport',{recipe,exportPath});
          toast('Экспортирован профиль '+file+'. Игровые файлы и пароли не включены.');
        }else if(th==='import'){
          const themePath=await request('pickTheme');if(!themePath)return;
          const id=await request('themeImport',{themePath});await load(id);
          toast(id.startsWith('own-')?'Шаблон добавлен':'Этот встроенный шаблон уже в каталоге');
        }else if(th==='remove'){
          ask('Удалить шаблон?',r.cfg.name+'. Рабочие серверы останутся без изменений.','Удалить',async()=>{
            toast(await request('themeRemove',{recipe,confirm:recipe}));await load();
          },true);
        }else if(th==='save'){
          const list=pool.filter(x=>x.present&&catalog.cores.includes(x.core));
          if(!list.length){modal('Свой шаблон',note('Сначала подключите сервер Minecraft Java в библиотеке.'));return}
          modal('Свой шаблон',`<label class="stack">Сервер<select id="th-source">${options(Object.fromEntries(list.map(x=>[x.id,x.name+' · '+x.core+' '+x.version])),list[0].id)}</select></label>
            <label class="stack">Название шаблона<input id="th-title" required maxlength="60" value="${esc(list[0].name)}"></label>
            <p>Сохранятся ядро, версия, память, режим игры, сложность, PvP, дальность, защита спавна и лимит игроков. Мир, моды и сетевые параметры можно перенести отдельно с резервной копией.</p>`,btn('agree','Сохранить','save','primary'),async()=>{
              const el=$('#th-title');if(!el.reportValidity())return;
              const sid=$('#th-source').value,name=el.value.trim();
              const id=await request('themeCreate',{sid,name});
              $('#dialog').close();await load(id);toast('Шаблон сохранён');
            });
          $('#th-source').onchange=e=>{$('#th-title').value=list.find(x=>x.id===e.target.value).name};
        }
      }catch(err){toast(err.message,true)}finally{b.disabled=false}
    };
  }
  try{await load()}catch(e){
    box.innerHTML=note(e.message,'warn')+button('retry','Повторить','refresh');
    box.querySelector('button').onclick=()=>window.renderThemes(box);
  }
};
})();
