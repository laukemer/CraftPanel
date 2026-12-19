'use strict';
(()=>{
 const categories={scenic:'Пейзажи',peaks:'Горы',cherry:'Вишнёвые рощи',valley:'Долины',island:'Острова',caves:'Огромные пещеры',rare:'Редкие биомы',land:'Необычный рельеф',structure:'Редкие структуры',village:'Деревни',build:'Для стройки',hardcore:'Хардкор',nostalgia:'Alpha и Beta',history:'Легендарные',anomaly:'Аномалии',popular:'Популярные'};
 const favoriteKey='craft.seeds.favorites';
 function readFavorites(){
   try{
     const ids=JSON.parse(localStorage.getItem(favoriteKey)||'[]');
     if(Array.isArray(ids))return new Set(ids.filter(id=>typeof id==='string'));
   }catch{}
   return new Set();
 }
 let favorites=readFavorites();
 const favorite=s=>action('favorite','','heart','seed-favorite',`data-favorite="${s.id}" aria-pressed="${favorites.has(s.id)}" aria-label="Избранное · ${esc(s.title)}" title="${favorites.has(s.id)?'Убрать из избранного':'В избранное'}"`);
 function toggleFavorite(s){
   const next=readFavorites();
   if(next.has(s.id))next.delete(s.id);else next.add(s.id);
   try{localStorage.setItem(favoriteKey,JSON.stringify([...next]));favorites=next}
   catch{toast('Не удалось сохранить избранное',true);return}
   document.querySelectorAll('[data-favorite="'+s.id+'"]').forEach(el=>{
     el.setAttribute('aria-pressed',String(next.has(s.id)));
     el.title=next.has(s.id)?'Убрать из избранного':'В избранное';
   });
   toast(next.has(s.id)?'Мир добавлен в избранное':'Мир убран из избранного');
 }
 const tags=s=>s.categories.map(k=>categories[k]).join(' · ');
 const versionLabel=v=>v.replace(/^a(?=\d)/,'Alpha ').replace(/^b(?=\d)/,'Beta ');
 const versions=s=>s.versions.map(versionLabel).join(', ');
 const unavailable=s=>s.historical?'Архивная версия без сборки сервера Mojang':'Для Java '+st.version+' не проверен';
 const types={default:'Обычный',amplified:'Расширенный (Amplified)'};
 const generation=key=>types[String(key).replace('minecraft:','').replace('normal','default')]||key;
 const position=p=>`X ${p.x}${p.y==null?'':' · Y '+p.y} · Z ${p.z}`;
 const titleOf=(s,i)=>s.photos[i]+' · '+s.title;
 const photo=(s,i)=>`seeds/${s.id}-${i+1}.jpg`;
 const picture=(s,i,small=false)=>`<img src="${small?'seeds/'+s.id+'-thumb-1.jpg':photo(s,i)}" alt="${esc(titleOf(s,i))}" width="1456" height="820" loading="${small?'lazy':'eager'}" decoding="async">`;
 const action=(what,title,i='',cls='',extra='')=>`<button type="button" class="${cls}" data-seed-do="${what}" ${extra}>${i?icon(i,16):''}${esc(title)}</button>`;
 const tool=(a,t,i)=>action(a,'',i,'ico',`aria-label="${t}" title="${t}"`);
 const opt=(value,name)=>`<option value="${esc(value)}">${esc(name)}</option>`;
 const filter=(id,label,items)=>`<label class="stack">${label}<select name="${id}">${items.map(([v,n])=>opt(v,n)).join('')}</select></label>`;
 const nextActions=s=>`${action('copy','Копировать','copy')}${action('apply','Применить','','primary',s.compatible?'':'disabled title="'+esc(unavailable(s))+'"')}`;
 const labels=s=>`<div class="seed-tags"><span>Java ${esc(versions(s))}</span><span>${esc(generation(s.generation))}</span></div>`;
 const point=p=>`<div class="seed-point">${icon('pin',15)}<span>${esc(p.label)}</span><code>${esc(position(p))}</code></div>`;
 const card=s=>`<article class="seed-card" data-sid="${esc(s.id)}">
   <button class="seed-cover seed-image" type="button" data-seed-do="more" aria-label="Подробнее о мире «${esc(s.title)}»">
    ${picture(s,0,true)}<span class="seed-count">${icon('layers',15)}${s.photos.length}</span>${labels(s)}
   </button>
   ${favorite(s)}<div class="seed-body">
    <div class="seed-byline"><span>${esc(categories[s.categories[0]])}</span><span>${esc(s.shader)}</span></div>
    <h2>${esc(s.title)}</h2><p>${esc(s.description)}</p>
    <small class="seed-biomes" title="${esc(tags(s))}">${esc(s.biomes.join(' · '))}</small>
    <div class="seed-coords">${s.points.slice(0,2).map(point).join('')}</div>
    <div class="seed-value">Сид <code>${esc(s.seed)}</code></div>
    ${s.compatible?'':'<small>'+esc(unavailable(s))+'</small>'}
    <div class="seed-actions">${action('more','Подробнее','','text')}${nextActions(s)}</div>
   </div></article>`;
 function images(root){
   root.querySelectorAll('.seed-image img').forEach(img=>{
     function update(){
       if(img.naturalWidth)img.classList.add('loaded');
       else img.closest('.seed-image')?.classList.add('missing');
     }
     img.onload=img.onerror=update;
     if(img.complete)update();
   });
 }
 function notifyCopy(el,text){
   request('copy',{text}).then(()=>{
     if(el.isConnected){el.dataset.copied='yes';const old=el.innerHTML;el.textContent='Скопировано';setTimeout(()=>{el.innerHTML=old;delete el.dataset.copied},1650)}
   }).catch(e=>{const error=el.closest('dialog')?.querySelector('[role=status]');if(error)error.textContent=e.message;else toast(e.message,true)});
 }
 function gallery(s,onApply,onFavorite){
   const dlg=document.createElement('dialog');
   dlg.className='seed-gallery';dlg.setAttribute('aria-labelledby','seed-title');
   dlg.innerHTML=`<div class="seed-stage">
      <div class="seed-view seed-image" tabindex="0" aria-label="Снимок мира"></div>
      <div class="seed-tools">${favorite(s)}${tool('zoom','Увеличить','magnify')}${tool('full','На весь экран','expand')}${tool('exit','Закрыть','close')}</div>
      <div class="seed-step">${tool('prev','Предыдущий кадр','right')}${tool('next','Следующий кадр','right')}</div>
      <div class="seed-caption" aria-live="polite"></div></div>
      <div class="seed-info"><div class="seed-strip">${s.photos.map((caption,i)=>`<button type="button" class="seed-image" data-slide="${i}" aria-label="${esc(caption)}">${picture(s,i)}</button>`).join('')}</div>
      <div class="seed-about"><div><h2 id="seed-title">${esc(s.title)}</h2>
      <p>${esc(s.description)}</p><p class="seed-meta">${esc(tags(s))}</p><p>Java ${esc(versions(s))} · ${esc(generation(s.generation))} · ${esc(s.shader)}<br>${esc(s.biomes.join(' · '))}</p>
      ${s.captureNote?'<p>'+esc(s.captureNote)+'</p>':''}
      ${s.historical?'<p>Исторический клиент. Точка появления в старых мирах может меняться.</p>':''}
      ${s.source?`<div class="seed-source">${action('source','Источник сида','copy','text','title="Скопировать ссылку"')}${s.score!==null?' · '+num(s.score)+' балл. на Reddit при отборе':''}</div>`:''}
      </div><div class="seed-coords">${s.points.map(point).join('')}</div></div>
      <div class="seed-actions"><code>${esc(s.seed)}</code>${nextActions(s)}</div>
      <div role="status">${s.compatible?'':esc(unavailable(s))}</div></div>`;
   document.body.append(dlg);dlg.showModal();
   const stage=dlg.querySelector('.seed-stage'),view=dlg.querySelector('.seed-view'),zoom=dlg.querySelector('[data-seed-do=zoom]'),full=dlg.querySelector('[data-seed-do=full]');
   let current=0,touch,drag;
   const expanded=()=>document.fullscreenElement===stage||stage.classList.contains('large');
   function title(button,t){button.title=t;button.setAttribute('aria-label',t)}
   function scale(on){
     view.classList.toggle('zoom',on);title(zoom,on?'Уменьшить':'Увеличить');
     zoom.setAttribute('aria-pressed',String(on));
     view.scrollTo((view.scrollWidth-view.clientWidth)/2,(view.scrollHeight-view.clientHeight)/2);
   }
   function slide(i){
     current=(i+s.photos.length)%s.photos.length;
     view.classList.remove('missing');view.innerHTML=picture(s,current);images(view);scale(false);
     dlg.querySelector('.seed-caption').textContent=`${current+1} / ${s.photos.length}   ·   ${s.photos[current]}`;
     dlg.querySelectorAll('[data-slide]').forEach((b,j)=>b.setAttribute('aria-current',String(current===j)));
   }
   function sync(){title(full,expanded()?'Выйти из полноэкранного режима':'На весь экран');scale(false)}
   async function toggleFull(){
     if(document.fullscreenElement===stage)await document.exitFullscreen();
     else if(stage.classList.contains('large'))stage.classList.remove('large');
     else try{await stage.requestFullscreen()}catch{stage.classList.add('large')}
     sync();
   }
   stage.onfullscreenchange=sync;
   view.ondblclick=()=>scale(!view.classList.contains('zoom'));
   view.ontouchstart=e=>{touch=e.touches.length===1?e.touches[0]:null};
   view.ontouchend=e=>{
     if(!touch||view.classList.contains('zoom'))return;
     const dx=e.changedTouches[0].clientX-touch.clientX,dy=e.changedTouches[0].clientY-touch.clientY;
     if(Math.abs(dx)>50&&Math.abs(dx)>Math.abs(dy))slide(current-Math.sign(dx));
   };
   view.onpointerdown=e=>{
     if(e.pointerType==='mouse'&&view.classList.contains('zoom')){
       e.preventDefault();view.setPointerCapture(e.pointerId);drag=[view.scrollLeft+e.clientX,view.scrollTop+e.clientY];
     }
   };
   view.onpointermove=e=>{if(drag)view.scrollTo(drag[0]-e.clientX,drag[1]-e.clientY)};
   view.onlostpointercapture=()=>drag=null;
   dlg.onkeydown=e=>{
     if(e.key==='ArrowRight'||e.key==='ArrowLeft'){e.preventDefault();slide(current+(e.key==='ArrowRight'?1:-1))}
     if(e.key==='Escape'&&expanded()){e.preventDefault();toggleFull()}
   };
   dlg.onclick=async e=>{
     const b=e.target.closest('button');if(!b||b.disabled||b.dataset.copied)return;
     if(b.dataset.slide!==undefined)return slide(+b.dataset.slide);
     switch(b.dataset.seedDo){
       case 'favorite':onFavorite(s);break;
       case 'zoom':scale(!view.classList.contains('zoom'));break;
       case 'full':await toggleFull();break;
       case 'exit':if(expanded())await toggleFull();else dlg.close();break;
       case 'prev':slide(current-1);break;
       case 'next':slide(current+1);break;
       case 'copy':notifyCopy(b,s.seed);break;
       case 'source':notifyCopy(b,s.source);break;
       case 'apply':dlg.close();onApply(s);break;
     }
   };
   dlg.onclose=()=>dlg.remove();images(dlg);slide(0);
 }

 function choose(seed,info){
   if(task)return toast(task);
   const id=activeId;
   const locked=st.running||st.busy;
   const mode=info.legacy?'<p>Исходный сервер запускается только с папкой <b>world</b>. Старый мир будет перенесён в backups.</p>':
    `<label class="stack">Действие<select id="seedMode">${opt('new','Создать отдельный мир')}${opt('replace','Заменить текущий мир')}</select></label>
    <label class="stack" id="seedFolder">Папка нового мира<input id="seedName" maxlength="63" value="world_${seed?.id||'new'}" autocomplete="off"></label>`;
   modal(seed?seed.title:'Свой сид',`<p>Java ${esc(info.version)} · Текущий мир <b>${esc(info.level)}</b></p>
    <label class="stack">Сид<input id="seedValue" maxlength="128" autocomplete="off" placeholder="Число или текст" ${seed?'readonly value="'+esc(seed.seed)+'"':''}></label>
    ${mode}<p>${seed?esc(generation(seed.generation))+' · Структуры включены':'Останутся текущие настройки генерации'}. Перед переключением панель создаст и проверит резервную копию.</p>
    ${locked?note('Сначала остановите сервер в разделе «Обзор».','warn'):''}<div id="seedError" role="alert"></div>`,
    btn('agree','Проверить','arrow','primary','off'),async()=>{
     if(task||activeId!==id||st.running||st.busy)return;
     const payload={sid:id,seed:$('#seedValue').value.trim(),catalogId:seed?.id,mode:$('#seedMode')?.value||'replace'};
     if(payload.mode==='new')payload.name=$('#seedName').value.trim();
     const err=$('#seedError');
     if(!payload.seed){err.textContent='Укажите сид.';return}
     if(payload.mode==='new'&&!/^[a-z0-9][a-z0-9_-]{0,62}$/i.test(payload.name)){err.textContent='Начните имя папки с латинской буквы или цифры. Допустимы дефис и подчёркивание.';return}
     task='Проверка мира…';rules();err.innerHTML='<i class="spinner"></i> Проверяем папки и настройки…';
     try{
       const p=await request('seedPlan',payload);
       if(!err.isConnected||!$('#dialog').open||id!==activeId)return;
       const change=p.mode==='replace';
       const body=[`${p.current} → ${p.target} · Сид ${p.seed} · ${generation(p.generation)}`,...p.warnings,'Панель создаст и проверит ZIP до смены мира. Генерация начнётся при запуске сервера.'].join('\n\n');
       ask(change?'Заменить текущий мир?':'Переключиться на новый мир?',body,change?'Создать копию и заменить':'Создать копию и переключить',
         confirm=>apply({...payload,proof:p.proof,confirm}),change,p.target);
       $('#dialog .modalbody p').classList.add('seed-plan');
     }catch(e){err.textContent=e.message}
     finally{task='';rules()}
   });
   const select=$('#seedMode');
   if(select)select.onchange=()=>$('#seedFolder').hidden=select.value!=='new';
   if(seed)($('#seedName')||$('#dialog [data-act="agree"]')).focus();
 }
 async function apply(data){
   if(task||data.sid!==activeId)return;
   task='Копирование и переключение мира…';rules();
   try{
     const r=await request('seedApply',data);
     summary('Мир подготовлен',[r.message,`Сид  ${r.seed}`,`Новый мир  ${r.target}`,`Копия  ${r.archive}`,r.retained?`Старый мир  ${r.retained}`:''].filter(Boolean).join('\n\n'));
     try{
       if(inFlight)await inFlight;
       if(data.sid!==activeId)return;
       await poll();
       const updated=await request('catalog',{sid:data.sid});
       if(data.sid===activeId){cat=updated;if(page==='seeds')renderPage()}
     }catch(e){toast('Мир подготовлен. Не удалось обновить список миров. '+e.message,true)}
   }catch(e){summary('Результат операции',e.message)}
   finally{task='';rules()}
 }
 let counter=0;
 window.renderSeeds=async box=>{
   const round=++counter,id=activeId;
   const current=()=>round===counter&&page==='seeds'&&activeId===id;
   box.innerHTML='<div class="seed-placeholder" role="status">Загружаем галерею…</div><div class="seed-grid" aria-hidden="true">'+'<div class="seed-skeleton"></div>'.repeat(6)+'</div>';
   const content=document.createElement('section');content.className='seed-root';
   try{
     const info=await request('seedCatalog');if(!current())return;
     const rows=info.seeds,all=key=>[...new Set(rows.flatMap(r=>r[key]))].sort((a,b)=>a.localeCompare(b,'ru',{numeric:true}));
     const entries=key=>all(key).map(v=>[v,key==='versions'?versionLabel(v):v]);
     favorites=readFavorites();
     content.innerHTML=`<div class="seed-toolbar">
       <div class="seed-query">${icon('search')}<input type="search" name="query" placeholder="Название, сид, биом или структура" aria-label="Поиск по каталогу" autocomplete="off"></div>
       ${filter('version','Версия',[['auto','Сервер · '+info.version],['','Все версии'],...entries('versions')])}
       ${action('filters','Фильтры','settings','','aria-controls="seedFilters" aria-expanded="false"')}
       ${action('own','Свой сид','plus','primary')}
     </div>
     <div id="seedFilters" hidden>
      ${filter('order','Сортировка',[['','Выбор редакции'],['title','По названию'],['version','Сначала новые версии'],['photos','Больше снимков'],['stars','Сначала избранное']])}
      ${filter('biome','Биом',[['','Все биомы'],...entries('biomes')])}
      ${filter('world','Генерация',[['','Любая'],...Object.entries(types)])}
      ${filter('rating','Популярность',[['','Все сиды'],['best','Сначала популярные'],['50','От 50 баллов'],['100','От 100 баллов']])}
      ${filter('rare','Редкие структуры',[['','Все миры'],['yes','Есть в подборке'],['no','Не отмечены']])}
     </div>
     <div class="seed-cats" role="group" aria-label="Категории">${Object.entries({all:'Все',stars:'Избранное',...categories}).map(([key,t])=>action('category',t,key==='stars'?'heart':'','',`data-category="${key}" aria-pressed="${key==='all'}"`)).join('')}</div>
     <div class="seed-results"><span role="status"></span>${action('random','Случайный сид','refresh','text','title="Выбрать рекомендованный мир из результатов"')}${action('clear','Сбросить фильтры','','text')}</div>
     <div class="seed-grid"></div>`;
     box.replaceChildren(content);
     const field=name=>content.querySelector('[name="'+name+'"]');
     let category='all',visible=[],previous;
     const onFavorite=row=>{
       toggleFavorite(row);
       if(category==='stars'||field('order').value==='stars')show();
     };
     const open=row=>gallery(row,s=>choose(s,info),onFavorite);
     function show(){
       const q=field('query').value.toLowerCase().trim(),ver=field('version').value,b=field('biome').value,g=field('world').value,score=field('rating').value,rare=field('rare').value;
       const order=field('order').value;
       visible=rows.filter(s=>
         (ver==='auto'?s.compatible:!ver||s.versions.includes(ver))&&
         (category==='all'||(category==='stars'?favorites.has(s.id):category==='popular'?s.score>=50:s.categories.includes(category)))&&
         (!b||s.biomes.includes(b))&&(!g||g===s.generation)&&(!rare||s.rare===(rare==='yes'))&&
         (!score||score==='best'||s.score>=Number(score))&&
         (!q||[s.title,s.description,s.seed,tags(s),versions(s),s.shader,...s.biomes,...s.points.map(p=>p.label)].join(' ').toLowerCase().includes(q)));
       if(score==='best'||category==='popular')visible.sort((a,b)=>(b.score??-1)-(a.score??-1));
       if(order==='title')visible.sort((a,b)=>a.title.localeCompare(b.title,'ru'));
       if(order==='version')visible.sort((a,b)=>a.historical===b.historical?b.versions[0].localeCompare(a.versions[0],'en',{numeric:true}):Number(a.historical)-Number(b.historical));
       if(order==='photos')visible.sort((a,b)=>b.photos.length-a.photos.length);
       if(order==='stars')visible.sort((a,b)=>Number(favorites.has(b.id))-Number(favorites.has(a.id)));
       content.querySelector('[data-seed-do=random]').disabled=!visible.length;
       const grid=content.querySelector('.seed-grid'),any=q||order||b||g||rare||score||category!=='all'||ver!=='auto';
       content.querySelector('[role=status]').textContent=`Показано ${visible.length} из ${rows.length} · ${ver==='auto'?'Java '+info.version:ver?'Java '+ver:'Все версии'}`+(score||category==='popular'?' · Баллы Reddit при отборе':'');
       content.querySelector('[data-seed-do=clear]').hidden=!any;
       content.querySelector('[data-seed-do=filters]').classList.toggle('chosen',!!(order||b||g||rare||score));
       content.querySelectorAll('[data-category]').forEach(btn=>btn.setAttribute('aria-pressed',String(btn.dataset.category===category)));
       grid.innerHTML=visible.map(card).join('')||`<div class="seed-empty">${icon('terrain',36)}<h2>${!any?'Для Java '+esc(info.version)+' пока нет проверенных снимков':'Совпадений нет'}</h2><p>Измените фильтры или введите собственный сид.</p>${action('all','Показать все миры')}</div>`;
       images(grid);
     }
     function reset(ver){
       content.querySelectorAll('input,select').forEach(el=>el.value='');
       field('version').value=ver;category='all';show();
     }
     content.oninput=show;
     content.onclick=e=>{
       const b=e.target.closest('button[data-seed-do]');if(!b||b.disabled||b.dataset.copied||!current())return;
       const row=rows.find(s=>s.id===b.closest('[data-sid]')?.dataset.sid);
       switch(b.dataset.seedDo){
         case 'filters':$('#seedFilters').hidden=!$('#seedFilters').hidden;b.setAttribute('aria-expanded',String(!$('#seedFilters').hidden));break;
         case 'category':
           category=b.dataset.category;
           if(['history','nostalgia'].includes(category)&&!/^[ab]\d/.test(field('version').value))field('version').value='';
           show();break;
         case 'clear':reset('auto');break;
         case 'all':reset('');break;
         case 'more':open(row);break;
         case 'favorite':onFavorite(row);break;
         case 'random':{
           const preferred=visible.filter(s=>s.recommended);
           let pool=preferred.length?preferred:visible;
           if(pool.length>1)pool=pool.filter(s=>s!==previous);
           previous=pool[Math.floor(Math.random()*pool.length)];
           if(previous)open(previous);
           break;
         }
         case 'own':choose(null,info);break;
         case 'copy':notifyCopy(b,row.seed);break;
         case 'apply':choose(row,info);break;
       }
     };
     show();
   }catch(e){
     if(!current())return;
     box.innerHTML=note(e.message,'warn')+btn('refresh','Повторить','refresh');
   }
 };
})();
