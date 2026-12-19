/* CraftPanel item studio. Command values are SNBT, never a shell or a script. */
(function studio(){
'use strict';
const en={
 'Предметы':'Items','Применить':'Apply','Закрыть':'Close','Все категории':'All categories','Оружие':'Weapons','Инструменты':'Tools','Броня':'Armor','Блоки':'Blocks','Еда':'Food','Зелья':'Potions','Ресурсы':'Materials','Транспорт':'Transport','Механизмы':'Redstone','Яйца призыва':'Spawn eggs','Декор':'Decor','Моды':'Mods','Другое':'Other',
 'Игрок':'Player','Количество':'Count','Сохранить шаблон':'Save preset','Шаблоны':'Presets','Каталог':'Catalog','Удалить':'Delete','Сбросить':'Reset','Зачарования':'Enchantments','Добавить':'Add','Название и описание':'Name & lore','Название':'Name','Цвет':'Color','Жирный':'Bold','Курсив':'Italic','Подчёркнутый':'Underlined','Зачёркнутый':'Strikethrough','Прочность':'Durability','Неразрушимость':'Unbreakable','Свойства':'Properties','Атрибуты':'Attributes','Операция':'Operation','Слот':'Slot','Значение':'Value','Уровень':'Level','Контейнер':'Container','Содержимое':'Contents','Название шаблона':'Preset name','Шаблон сохранён':'Preset saved','Выдать':'Give','Сохранить':'Save','Зелье':'Potion','Эффекты':'Effects','Длительность, с':'Duration, s','Скрыть частицы':'Hide particles','Основная рука':'Main hand','Вторая рука':'Off hand','Голова':'Head','Грудь':'Chest','Ноги':'Legs','Ступни':'Feet','Любой':'Any','Сложение':'Add','К базовому':'Base multiplier','К итогу':'Total multiplier','Цвет кожи':'Leather color','Название книги':'Book title','Автор':'Author','Страницы':'Pages','Книга':'Book','Фейерверк':'Firework','Форма':'Shape','Полёт':'Flight','Искры':'Twinkle','След':'Trail','Голова игрока':'Player head','Ник игрока':'Player name','Карта':'Map','Блеск':'Glint','По умолчанию':'Default','Включён':'On','Выключен':'Off','Текст':'Text','Изменить цвет':'Tint','Настроить':'Customize','Ничего не найдено':'No matches','Выберите игрока':'Select a player','Нет игроков в сети':'No players online','Ожидание запуска сервера':'Waiting for the server to start','Загружаем предметы':'Loading items','Собираем каталог из файлов Minecraft…':'Building the catalog from Minecraft files…','Загрузить из Mojang':'Download from Mojang','Не найден клиент нужной версии':'Matching game client not found','Показать команду':'Show command','Команда':'Command','Шаблонов пока нет':'No presets yet','Сохраните настроенный предмет кнопкой в редакторе.':'Use the bookmark button in the editor to save a customized item.','Добавить эффект':'Add effect','Отмена':'Cancel','Проверьте значения':'Check the field values','Цена ремонта':'Repair cost','Осталось':'Remaining','Цвет взрыва':'Explosion color','Малый шар':'Small ball','Большой шар':'Large ball','Звезда':'Star','Крипер':'Creeper','Вспышка':'Burst','Добавить чары':'Add enchantment','Добавить атрибут':'Add modifier','Редактор':'Editor','Вернуться к каталогу':'Back to catalog','Свойства предмета':'Item properties','Поиск по названию или ID…':'Search by name or ID…','Взрыв':'Explosion','Прочее':'More','Редкость':'Rarity','Обычная':'Common','Необычная':'Uncommon','Редкая':'Rare','Эпическая':'Epic','Код модели':'Model data','Ник':'Name','Нет подходящих предметов':'No matching items','Шаблон удалён':'Preset removed','Каталог недоступен':'Catalog unavailable','Компонент':'Component','Название по умолчанию':'Default name','С новой строки':'One line per entry','Поддерживаются русские и английские названия':'Search in Russian or English','Добавить предмет':'Add item','Заменяет базовые атрибуты предмета.':'Replaces the default item modifiers.','Данные NBT':'NBT data','Дополнительно':'Advanced','Скрыть подсказку':'Hide tooltip','Копировать':'Copy','Тип':'Type','Предмет':'Item','Без эффекта':'No effect','Загрузка…':'Loading…','Скопировано':'Copied','Повторить':'Retry','Размер стопки':'Stack size','Проверить':'Check','Книга зачарований':'Enchanted book','Рог':'Horn','Отделка брони':'Armor trim','Узор':'Pattern','Материал':'Material','Новый предмет':'New item','Только для этой версии':'Only for this version','Предыдущая страница':'Previous page','Следующая страница':'Next page','Подготовка текстур…':'Preparing textures…','Удалить этот шаблон?':'Delete this preset?','Предметы в игре останутся без изменений.':'Items in the game will not change.'
};
window.ITEM_EN=en;
const english=()=>window.language==='en';
const T=(ru,eng)=>english()?(eng||en[ru]||ru):ru;
const vs=(v,maj,min,patch=0)=>{
  const a=v.split('.').map(Number);return a[0]>maj||a[0]===maj&&(a[1]>min||a[1]===min&&(a[2]||0)>=patch);
};
const strip=id=>id.replace(/^minecraft:/,'');
function guard(ok,ru,en){if(!ok)throw new Error(T(ru,en))}
const checkedId=id=>{guard(/^[a-z0-9._-]+:[a-z0-9._/-]+$/.test(id),'Неверный ID предмета','Invalid item ID');return id};
function int(n,min,max){
  guard(String(n).trim()!==''&&Number.isInteger(+n)&&n>=min&&n<=max,`Введите целое число от ${min} до ${max}.`,`Enter an integer from ${min} to ${max}.`);
  return Number(n);
}
function rgb(hex){
  guard(/^#[a-f\d]{6}$/i.test(hex),'Проверьте цвет','Invalid color');
  return parseInt(hex.slice(1),16);
}
const q=s=>JSON.stringify(String(s));
const wrap=p=>'['+p.join(',')+']';
const compound=obj=>'{'+Object.keys(obj).map(k=>(/^\w+$/.test(k)?k:q(k))+':'+obj[k]).join(',')+'}';
function rawValue(value,objectOnly=false){
  const s=value.trim(),stack=[];
  let quote='',escNext=false;
  const fail=()=>guard(false,'Проверьте синтаксис SNBT и парные скобки.','Check SNBT syntax and matching brackets.');
  if(!s||s.length>20000||(objectOnly&&s[0]!=='{')||/[\0-\x1f]/.test(s))fail();
  for(let i=0;i<s.length;i++){
    const c=s[i];
    if(quote){
      if(escNext)escNext=false;
      else if(c==='\\')escNext=true;
      else if(c===quote)quote='';
    }else if(c==='"'||c==="'")quote=c;
    else if(c==='{'||c==='['){stack.push(c);if(stack.length>64)fail()}
    else if(c==='}'||c===']'){
      if(stack.pop()!==(c==='}'?'{':'['))fail();
      if(!stack.length&&i<s.length-1)fail();
    }else if(!stack.length && /[\s,=]/.test(c))fail();
  }
  if(quote||stack.length)fail();
  return s;
}
const oldEffects=['','speed','slowness','haste','mining_fatigue','strength','instant_health','instant_damage','jump_boost','nausea','regeneration','resistance','fire_resistance','water_breathing','invisibility','blindness','night_vision','hunger','weakness','poison','wither','health_boost','absorption','saturation','glowing','levitation','luck','unluck','slow_falling','conduit_power','dolphins_grace','bad_omen','hero_of_the_village','darkness'];
const shapes=['small_ball','large_ball','star','creeper','burst'];
const operations=['add_value','add_multiplied_base','add_multiplied_total'];
function initial(id){return {id,count:1,enchants:[],attributes:[],effects:[],contents:[],components:[],color:'#67e8b3',tint:'#a06540',explosionColor:'#f67e6c',explosionShape:'small_ball',flight:1,format:'',potion:'',model:'',horn:'',trim:'',trimMaterial:'iron',pages:'',lore:'',name:'',glint:'',rarity:''}}
function compile(d,v,meta={}){
  const modern=vs(v,1,20,5),flat=vs(v,1,21,5),nameId=vs(v,1,21),compact=vs(v,1,21,2);
  const id=checkedId(d.id),item=strip(id),c={},nbt={},display={};
  const text=o=>flat?JSON.stringify(o):q(JSON.stringify(o));
  const name=d.name.trim();
  if(name){
    const value={text:name,italic:!!d.italic};
    if(d.colored){rgb(d.color);value.color=d.color}
    for(const k of ['bold','underlined','strikethrough'])if(d[k])value[k]=true;
    c.custom_name=display.Name=text(value);
  }
  if(d.lore.trim()){
    const lines=d.lore.split(/\r?\n/);
    guard(lines.length<=256,'Не больше 256 строк описания.','Limit lore to 256 lines.');
    c.lore=display.Lore=wrap(lines.map(s=>!vs(v,1,14)?q(s):text({text:s,italic:false})));
  }
  if(d.enchants.length){
    const map={},list=[];
    for(const e of d.enchants){
      const lvl=int(e.level,1,modern?255:32767);
      const key='minecraft:'+e.key;
      guard(!Object.hasOwn(map,key),'Зачарования не должны повторяться.','Duplicate enchantment.');
      map[key]=lvl;
      list.push(compound({id:q(key),lvl:lvl+'s'}));
    }
    const stored=item==='enchanted_book';
    c[stored?'stored_enchantments':'enchantments']=flat?compound(map):compound({levels:compound(map)});
    nbt[stored?'StoredEnchantments':'Enchantments']=wrap(list);
  }
  if(d.left!==undefined&&d.left!==''&&meta.durability){
    c.damage=nbt.Damage=meta.durability-int(d.left,1,meta.durability);
  }
  if(d.unbreakable){c.unbreakable='{}';nbt.Unbreakable='1b'}
  if(d.repair!==undefined&&d.repair!=='')c.repair_cost=nbt.RepairCost=int(d.repair,0,2147483647);
  if(d.tintEnabled){
    const n=rgb(d.tint);
    c.dyed_color=flat?n:compound({rgb:n});display.color=n;
  }
  if(d.attributes.length){
    const attrs=d.attributes.map((a,i)=>{
      const amount=Number(a.amount);guard(a.amount!==''&&Number.isFinite(amount)&&Math.abs(amount)<=1e8,'Проверьте значение атрибута.','Invalid attribute amount.');
      const key=compact?a.key:(['block_interaction_range','entity_interaction_range','block_break_speed','sweeping_damage_ratio','mining_efficiency','sneaking_speed','submerged_mining_speed'].includes(a.key)?'player.':'generic.')+a.key;
      const attr=q('minecraft:'+key),number=String(amount)+'d',op=int(a.op,0,2);
      const uuid='[I;12345,67890,7001,'+(100+i)+']';
      const out=modern?{type:attr,amount:number,operation:q(operations[op])}:{AttributeName:attr,Amount:number,Operation:op,Name:q('CraftPanel '+i)};
      if(modern&&nameId)out.id=q('craftpanel:modifier_'+i);
      else if(modern)Object.assign(out,{uuid,name:q('CraftPanel '+i)});
      else if(vs(v,1,16))out.UUID=uuid;
      else Object.assign(out,{UUIDMost:'1L',UUIDLeast:(100+i)+'L'});
      if(a.slot!=='any')out[modern?'slot':'Slot']=q(a.slot);
      return compound(out);
    });
    c.attribute_modifiers=flat?wrap(attrs):compound({modifiers:wrap(attrs)});nbt.AttributeModifiers=wrap(attrs);
  }
  if(d.model!==''){
    const n=int(d.model,-2147483648,2147483647);
    c.custom_model_data=vs(v,1,21,4)?'{floats:['+n+'f]}':n;nbt.CustomModelData=n;
  }
  if(d.glint)c.enchantment_glint_override=d.glint==='on'?'true':'false';
  if(d.rarity)c.rarity=q(d.rarity);
  if(d.trim)c.trim=nbt.Trim=compound({material:q('minecraft:'+d.trimMaterial),pattern:q('minecraft:'+d.trim)});
  if(d.horn)c.instrument=nbt.instrument=q('minecraft:'+d.horn);
  if(d.mapId!==undefined&&d.mapId!=='')c.map_id=nbt.map=int(d.mapId,0,2147483647);
  if(d.effects.length||d.potion){
    const stew=item==='suspicious_stew',current=vs(v,1,20,2),pot={};
    if(d.potion)pot.potion=nbt.Potion=q('minecraft:'+d.potion);
    if(d.effects.length){
      const effects=d.effects.map(e=>{
        const duration=int(e.seconds,1,1000000)*20,amplifier=int(e.level,1,modern?256:128)-1,show=e.hidden?'0b':'1b';
        const ef=q('minecraft:'+e.key),legacy=oldEffects.indexOf(e.key)+'b';
        if(stew)return compound(current?{id:ef,duration}:{EffectId:legacy,EffectDuration:duration});
        return compound(current?{id:ef,duration,amplifier,show_particles:show}:{Id:legacy,Duration:duration,Amplifier:amplifier+'b',ShowParticles:show});
      });
      if(stew)c.suspicious_stew_effects=nbt[current?'effects':'Effects']=wrap(effects);
      else pot.custom_effects=nbt[current?'custom_potion_effects':'CustomPotionEffects']=wrap(effects);
    }
    if(!stew)c.potion_contents=compound(pot);
  }
  if(d.contents.length){
    const slots=new Set();
    const contents=d.contents.map((row,i)=>{
      let n=int(row.count,1,meta.maxFor?.(row.id)||64),slot=int(row.slot,1,meta.slots||27)-1;
      const itemId=q(checkedId(row.id));
      guard(!slots.has(slot),'Два предмета в одной ячейке.','Two items occupy the same slot.');slots.add(slot);
      if(meta.bundle||meta.ammo)return compound(modern?{id:itemId,count:n}:{id:itemId,Count:n+'b'});
      return compound(modern?{slot,item:compound({id:itemId,count:n})}:{Slot:slot+'b',id:itemId,Count:n+'b'});
    });
    if(meta.bundle)c.bundle_contents=nbt.Items=wrap(contents);
    else if(meta.ammo){c.charged_projectiles=nbt.ChargedProjectiles=wrap(contents);nbt.Charged='1b'}
    else {c.container=wrap(contents);nbt.BlockEntityTag=compound({Items:wrap(contents)})}
  }
  if(d.pages||d.author||d.bookTitle){
    const written=item==='written_book',content={};
    if(written){
      guard(d.author?.trim()&&d.bookTitle?.trim(),'Укажите автора и название книги.','Specify the author and title.');
      content.title=nbt.title=q(d.bookTitle);content.author=nbt.author=q(d.author);
    }
    const pages=d.pages.split(/\r?\n---\r?\n/);
    guard(pages.length<=100&&pages.every(p=>p.length<=1024),'До 100 страниц по 1024 символа.','Up to 100 pages of 1024 characters each.');
    content.pages=nbt.pages=wrap(pages.map(p=>written?text({text:p}):q(p)));
    c[written?'written_book_content':'writable_book_content']=compound(content);
  }
  if(d.owner){
    guard(/^[a-zA-Z0-9_]{1,16}$/.test(d.owner),'Проверьте ник игрока.','Invalid profile name.');
    c.profile=compound({name:q(d.owner)});nbt.SkullOwner=q(d.owner);
  }
  if(d.explode||d.flightEdited){
    const n=rgb(d.explosionColor);
    const ex=compound({shape:q(d.explosionShape),colors:'[I;'+n+']',has_trail:d.trail?'1b':'0b',has_twinkle:d.twinkle?'1b':'0b'});
    const old=compound({Type:shapes.indexOf(d.explosionShape)+'b',Colors:'[I;'+n+']',Trail:d.trail?'1b':'0b',Flicker:d.twinkle?'1b':'0b'});
    if(item==='firework_star'){c.firework_explosion=ex;nbt.Explosion=old}
    else{
      const flight=int(d.flight,1,3);
      c.fireworks=compound({flight_duration:flight,explosions:wrap(d.explode?[ex]:[])});
      nbt.Fireworks=compound({Flight:flight+'b',Explosions:wrap(d.explode?[old]:[])});
    }
  }
  if(Object.keys(display).length)nbt.display=compound(display);
  if(d.raw?.trim()){
    const raw=rawValue(d.raw,true);
    if(modern)c.custom_data=raw;
    else if(raw.length>2)nbt.extra=raw.slice(1,-1);
  }
  for(const entry of d.components){
    guard(/^[a-z0-9_./:-]+$/.test(entry.key)&&!Object.hasOwn(c,entry.key),'Компонент уже настроен или недоступен.','Duplicate or unavailable component.');
    c[entry.key]=rawValue(entry.value);
  }
  let stack='';
  if(modern&&Object.keys(c).length)stack=wrap(Object.entries(c).map(([k,val])=>(k.includes(':')?k:'minecraft:'+k)+'='+val));
  else if(!modern&&Object.keys(nbt).length){
    const extra=nbt.extra;delete nbt.extra;
    stack=compound(nbt);
    if(extra)stack=stack.slice(0,-1)+(stack.length>2?',':'')+extra+'}';
  }
  guard(!/[\0-\x1f]/.test(stack)&&stack.length<29000,'Слишком много данных для одной команды.','Too much data for one command.');
  return id+stack;
}
function makeGive(player,d,v,meta){
  guard(/^[a-zA-Z0-9_]{1,16}$/.test(player),'Выберите игрока','Select a player');
  return 'give '+player+' '+compile(d,v,meta)+' '+int(d.count,1,(meta.stack||64)*100);
}
window.ItemStudio={initial,compile,makeGive};


let catalog,root,chosen,meta,draft,recipient='',find='',group='all',index=0,mode='catalog',revision=0,extraFilters={};
const sizePage=72;
const categories={all:'Все категории',weapon:'Оружие',tools:'Инструменты',armor:'Броня',block:'Блоки',food:'Еда',potion:'Зелья',materials:'Ресурсы',transport:'Транспорт',redstone:'Механизмы',mobs:'Яйца призыва',decor:'Декор',mod:'Моды',other:'Другое'};
const normalize=s=>String(s||'').toLowerCase().replace(/ё/g,'е').replace(/[_-]/g,' ').trim();
const sort=(a,b)=>a.label.localeCompare(b.label,english()?'en':'ru');
const node=s=>root.querySelector(s);
const selectedMeta=id=>catalog.map.get(id);
const ver=(a,b,c)=>vs(catalog.version,a,b,c);
function category(item){
  const key=item.key,set=[];
  if(!item.id.startsWith('minecraft:'))set.push('mod');
  if(item.block)set.push('block');
  if(/_(?:sword|spear|axe)$|^(?:bow|crossbow|shield|arrow|tipped_arrow|spectral_arrow|mace|trident|fire_charge|tnt|wind_charge)$/.test(key))set.push('weapon');
  if(/_(?:pickaxe|axe|hoe|shovel|on_a_stick)$|^(?:elytra|flint_and_steel|fishing_rod|brush|compass|clock|shears|spyglass|lead|bucket|bundle|recovery_compass|name_tag|map|filled_map)$/.test(key))set.push('tools');
  if(/(?:_helmet|_chestplate|_leggings|_boots|_armor)$|^(?:shield|elytra)$/.test(key))set.push('armor');
  if(item.flags.includes('food'))set.push('food');
  if(/(?:potion|tipped_arrow|glass_bottle|brewing_stand|fermented_spider_eye|dragon_breath|blaze_powder|suspicious_stew|ominous_bottle)$/.test(key))set.push('potion');
  if(/(?:_ingot|_nugget|_shard|_gem|_dust|_ore|_rod|_scrap|_dye|_stick)$|^(?:raw_|diamond|coal|emerald|charcoal|flint|copper|lapis_lazuli|quartz|iron|redstone|amethyst|netherite|gold|leather|paper|stick|bone|feather|clay_ball|string|gunpowder|slime_ball|wheat|glowstone|snowball)/.test(key))set.push('materials');
  if(/(?:boat|raft|minecart|rail|saddle)$/.test(key))set.push('transport');
  if(/(?:redstone|hopper|rail|repeater|piston|lever|comparator|button|pressure_plate|dispenser|dropper|tripwire|sensor|observer|crafter|daylight_detector|note_block|target)/.test(key))set.push('redstone');
  if(key.endsWith('_spawn_egg'))set.push('mobs');
  if(/(?:_banner|_carpet|_bed|_sign|painting|item_frame|flower_pot|bookshelf|candle|lantern|torch|_head|_skull|armor_stand|_pot)$/.test(key))set.push('decor');
  return set.length?set:['other'];
}
function initCatalog(data){
  const facts=JSON.parse(data.facts),source=JSON.parse(data.catalog),labels=source.labels;
  const items=source.rows.map(([id,en,ru,block,image],i)=>{
    const key=strip(id),label=(english()?en:ru)||en||ru||key,[stack,durability,props]=facts.items[key]||[64,0,''];
    const flags=props.split(' '),bundle=flags.includes('bundle_contents'),ammo=flags.includes('charged_projectiles');
    const slots=bundle?64:ammo?3:!flags.includes('container')?0:({hopper:5,dispenser:9,dropper:9,furnace:3,smoker:3,blast_furnace:3,brewing_stand:5,crafter:9,chiseled_bookshelf:6,decorated_pot:1})[key]||27;
    const row={key,id,label,block,image:image?'https://items.example/'+data.key+'/'+i+'.png':'',search:normalize([id,en,ru].join(' ')),stack,durability,flags,bundle,ammo,slots,maxFor:id=>selectedMeta(id)?.stack};
    row.groups=category(row);
    return row;
  });
  const primary=['diamond_sword','diamond_pickaxe','netherite_chestplate','elytra','mace','bow','trident','totem_of_undying','enchanted_golden_apple','potion','firework_rocket','enchanted_book','diamond','emerald','netherite_ingot','shulker_box','grass_block','oak_log','stone','chest','torch','iron_ingot','gold_ingot','lapis_lazuli','ender_pearl','shield','leather_helmet','player_head','written_book','writable_book','redstone','tnt','water_bucket','obsidian','oak_planks'];
  const rank=i=>primary.includes(i.key)?primary.indexOf(i.key):100;
  items.sort((a,b)=>rank(a)-rank(b)||sort(a,b));
  return {version:data.version,lang:window.language,labels,facts,items,map:new Map(items.map(item=>[item.id,item])),failures:source.failures,russian:data.russian,id:data.key};
}
function label(key){
  const p=catalog.labels[key]||[];
  return p[english()?0:1]||p[0]||key.split('.').pop().replaceAll('_',' ');
}
function list(prefix,keys){
  return Object.fromEntries(keys.map(k=>[k,label(prefix+k)]).sort((a,b)=>a[1].localeCompare(b[1])));
}
function populate(){
  const f=catalog.facts;
  const filtered=(prefix,keys)=>list(prefix,keys.filter(k=>Object.hasOwn(catalog.labels,prefix+k)));
  const effects=filtered('effect.minecraft.',f.mob_effect);
  const attrs=f.attribute.map(k=>[k,catalog.labels['attribute.name.'+k]?'attribute.name.'+k:'attribute.name.generic.'+k]).filter(([,v])=>catalog.labels[v]);
  const potions={'':T('Без эффекта')};
  for(const key of f.potion){
    const type=key.replace(/^(?:long|strong)_/,'');
    const id='item.minecraft.potion.effect.'+type;
    if(catalog.labels[id])potions[key]=label(id)+(key.startsWith('long_')?' +':key.startsWith('strong_')?' II':'');
  }
  const enchants=filtered('enchantment.minecraft.',Object.keys(f.enchantments).filter(k=>chosen.key==='enchanted_book'||f.enchantments[k][1].includes(chosen.key)));
  const pref=prefix=>Object.fromEntries(Object.keys(catalog.labels).filter(k=>k.startsWith(prefix)).map(k=>[k.slice(prefix.length),label(k)]));
  meta={...chosen,effectTypes:effects,attributeTypes:Object.fromEntries(attrs.map(([k,a])=>[k,label(a)])),potionTypes:potions,enchantTypes:enchants,
    trimTypes:pref('trim_pattern.minecraft.'),materialTypes:pref('trim_material.minecraft.'),instruments:pref('instrument.minecraft.'),
    canDye:f.dyeable.includes(chosen.key),canTrim:ver(1,20)&&f.trimmable.includes(chosen.key),isPotion:chosen.flags.includes('potion_contents'),isStew:chosen.key==='suspicious_stew'};
}
const picture=i=>i.image?`<img draggable="false" alt="" src="${esc(i.image)}">`:icon('box',25);
const action=(a,label,ico='',style='',attrs='')=>`<button type="button" class="${style}" data-studio="${a}" ${attrs}>${ico?icon(ico,16):''}${esc(T(label))}</button>`;
const miniBtn=(a,name,ico,attrs='')=>action(a,'',ico,'ico',`title="${esc(T(name))}" aria-label="${esc(T(name))}" ${attrs}`);
const keyName=()=> 'craft.itemPresets.v2.'+catalog.version;
function presets(){
  try{
    const list=JSON.parse(localStorage.getItem(keyName())||'[]');
    return Array.isArray(list)?list.filter(p=>p?.draft?.id&&selectedMeta(p.draft.id)):[];
  }catch{return []}
}
function choose(id,saved=null){
  chosen=selectedMeta(id);
  if(!chosen)return;
  draft=saved?structuredClone(saved):initial(id);
  populate();extraFilters={};
  renderFields();
  root.querySelectorAll('[data-id]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.id===id)));
}
function renderGrid(){
  const slots=node('#tile-list'),words=normalize(find).split(/\s+/).filter(Boolean);
  const saved=mode==='templates';
  const results=(saved?presets().map((preset,n)=>({...selectedMeta(preset.draft.id),preset,n})):catalog.items)
      .filter(i=>(group==='all'||i.groups.includes(group))&&words.every(w=>i.search.includes(w)||normalize(i.preset?.title).includes(w)));
  const pages=Math.max(1,Math.ceil(results.length/sizePage));
  index=Math.max(0,Math.min(index,pages-1));
  node('#item-count').textContent=results.length.toLocaleString(english()?'en-US':'ru-RU');
  const fragment=results.slice(index*sizePage,(index+1)*sizePage);
  slots.innerHTML=fragment.map(i=>`<div class="itemcell"><button type="button" data-studio="pick" data-id="${esc(i.id)}" data-index="${i.n??''}" title="${esc(i.label+' · '+i.id)}" aria-pressed="${chosen?.id===i.id}"><span>${picture(i)}</span><strong>${esc(i.preset?.title||i.label)}</strong>${i.preset?'<small>×'+esc(i.preset.draft.count)+'</small>':''}</button>${saved?miniBtn('delete','Удалить','close','data-index="'+i.n+'"'):''}</div>`).join('');
  if(!results.length){
    slots.innerHTML=`<div class="empty">${icon('search',24)}<strong>${saved&&!presets().length?T('Шаблонов пока нет'):T('Ничего не найдено')}</strong>${saved&&!presets().length?T('Сохраните настроенный предмет кнопкой в редакторе.'):''}</div>`;
  }
  slots.scrollTop=0;
  node('#items-page').textContent=(index+1)+' / '+pages;
  node('[data-studio=prev]').disabled=!index;
  node('[data-studio=next]').disabled=index>=pages-1;
}
const showError=text=>{const el=node('#item-error');if(el){el.hidden=!text;el.textContent=text}};
const field=(name,body,cls='')=>`<label class="studio-field ${cls}"><span>${esc(T(name))}</span>${body}</label>`;
function get(path){return path.split('.').reduce((value,k)=>value?.[k],draft)}
function set(path,value){const keys=path.split('.'),key=keys.pop(),obj=keys.reduce((o,k)=>o[k],draft);obj[key]=value}
const control=(key,type='text',extra='')=>`<input type="${type}" data-draft="${key}" name="${key}" autocomplete="off" value="${esc(get(key))}" ${extra}>`;
const number=(key,min,max,extra='')=>control(key,'number',`min="${min}" max="${max}" step="1" ${extra}`);
const select=(key,values)=>`<select data-draft="${key}" name="${key}">${options(values,String(get(key)))}</select>`;
const textarea=(key,max,example)=>`<textarea data-draft="${key}" name="${key}" autocomplete="off" maxlength="${max}" rows="3" placeholder="${esc(example)}">${esc(get(key))}</textarea>`;
const toggle=(key,name)=>`<label class="studio-check"><input type="checkbox" name="${key}" data-draft="${key}" ${get(key)?'checked':''}><span>${esc(T(name))}</span></label>`;
const pair=(...xs)=>'<div class="studio-pair">'+xs.join('')+'</div>';
const chips=(...xs)=>'<div class="studio-chips">'+xs.join('')+'</div>';
const section=(name,body,n='',open=false)=>`<details data-section="${esc(name)}" ${open?'open':''}><summary>${esc(T(name))}${n?'<em>'+esc(n)+'</em>':''}${icon('chevron',15)}</summary><div class="studio-section">${body}</div></details>`;
const remove=(field,i)=>miniBtn('remove','Удалить','close',`data-list="${field}" data-index="${i}"`);
const add=(field,title='Добавить')=>action('append',title,'plus','it-add',`data-list="${field}"`);
function renderFields(){
  const opened=new Set([...root.querySelectorAll('[data-section][open]')].map(e=>e.dataset.section));
  const last=node('#studio-controls')?.scrollTop||0;
  const d=draft,k=chosen.key,modern=ver(1,20,5),f=catalog.facts;
  const sections=[];
  const place=(name,body,n='')=>sections.push(section(name,body,n,opened.has(name)));
  const keyFlags=chosen.flags;
  const basic=[];
  if(meta.durability){
    basic.push(pair(field('Осталось',number('left',1,meta.durability,`placeholder="${meta.durability} / ${meta.durability}"`)),field('Цена ремонта',number('repair',0,2147483647,'placeholder="0"'))),toggle('unbreakable','Неразрушимость'));
  }
  if(meta.canDye)basic.push(pair(toggle('tintEnabled','Изменить цвет'),field('Цвет кожи',control('tint','color'))));
  if(basic.length)place(meta.canDye?'Свойства':'Прочность',basic.join(''),meta.durability?(d.left||meta.durability)+' / '+meta.durability:'');
  if(Object.keys(meta.enchantTypes).length){
    const rows=d.enchants.map((e,i)=>pair(field('Зачарования',select('enchants.'+i+'.key',meta.enchantTypes)),field('Уровень',number('enchants.'+i+'.level',1,modern?255:32767),'narrow'),remove('enchants',i))).join('');
    place('Зачарования',rows+(d.enchants.length<Object.keys(meta.enchantTypes).length?add('enchants','Добавить чары'):''),d.enchants.length);
  }
  if(meta.isPotion||meta.isStew){
    const effects=d.effects.map((e,i)=>`<div class="studio-sub">${pair(field('Эффекты',select('effects.'+i+'.key',meta.effectTypes)),remove('effects',i))}
      ${pair(field('Длительность, с',number('effects.'+i+'.seconds',1,1000000)),meta.isStew?'':field('Уровень',number('effects.'+i+'.level',1,modern?256:128)))}
      ${meta.isStew?'':toggle('effects.'+i+'.hidden','Скрыть частицы')}</div>`).join('');
    place(meta.isPotion?'Зелье':'Эффекты',(meta.isPotion?field('Тип',select('potion',meta.potionTypes)):'')+effects+add('effects','Добавить эффект'),d.effects.length);
  }
  if(k==='player_head')place('Голова игрока',field('Ник игрока',control('owner','text','list="head-names" maxlength="16"'))+`<datalist id="head-names">${allNames().map(n=>'<option value="'+esc(n)+'"></option>').join('')}</datalist>`);
  if(k==='written_book'||k==='writable_book'){
    const top=k==='written_book'?field('Название книги',control('bookTitle','text','maxlength="32"'))+field('Автор',control('author','text','maxlength="32"')):'';
    place('Книга',top+field('Страницы',textarea('pages',22000,T('Между страницами введите --- на отдельной строке.','Use --- on its own line between pages.'))));
  }
  if(k==='firework_rocket'||k==='firework_star')place('Фейерверк',(k==='firework_rocket'?field('Полёт',number('flight',1,3)):'')+toggle('explode','Взрыв')+pair(field('Форма',select('explosionShape',Object.fromEntries(shapes.map((s,i)=>[s,T(['Малый шар','Большой шар','Звезда','Крипер','Вспышка'][i])])))),field('Цвет взрыва',control('explosionColor','color')))+chips(toggle('twinkle','Искры'),toggle('trail','След')));
  if(k==='goat_horn'&&Object.keys(meta.instruments).length)place('Рог',field('Тип',select('horn',{'':T('По умолчанию'),...meta.instruments})));
  if(k==='filled_map')place('Карта',field('ID',number('mapId',0,2147483647)));
  if(meta.slots){
    const contents=d.contents.map((row,i)=>{
      const contained=selectedMeta(row.id);
      return `<div class="studio-sub"><div class="stackchoice">${picture(contained)}<strong>${esc(contained.label)}</strong>${remove('contents',i)}</div>
      ${pair(!meta.bundle&&!meta.ammo?field('Слот',number('contents.'+i+'.slot',1,meta.slots)):'',field('Количество',number('contents.'+i+'.count',1,contained.stack)))}</div>`;
    }).join('');
    place('Содержимое',contents+(d.contents.length<meta.slots?action('inside','Добавить предмет','plus','it-add'):'')+`<div id="inside-picker" hidden></div>`,d.contents.length);
  }
  place('Название и описание',field('Название',control('name','text',`maxlength="120" placeholder="${esc(chosen.label)}"`))+
    pair(toggle('colored','Изменить цвет'),field('Цвет',control('color','color')))+
    chips(toggle('bold','Жирный'),toggle('italic','Курсив'),toggle('underlined','Подчёркнутый'),toggle('strikethrough','Зачёркнутый'))+
    field('Описание · Lore',textarea('lore',3000,T('С новой строки'))));
  if(meta.canTrim&&Object.keys(meta.trimTypes).length)place('Отделка брони',pair(field('Узор',select('trim',{'':T('По умолчанию'),...meta.trimTypes})),field('Материал',select('trimMaterial',meta.materialTypes))));
  if(Object.keys(meta.attributeTypes).length&&ver(1,16)){
    const attrs=d.attributes.map((a,i)=>`<div class="studio-sub">
      ${pair(field('Атрибуты',select('attributes.'+i+'.key',meta.attributeTypes)),remove('attributes',i))}
      ${pair(field('Значение',control('attributes.'+i+'.amount','number','step="any" min="-100000000" max="100000000"')),field('Операция',select('attributes.'+i+'.op',{'0':T('Сложение'),'1':T('К базовому'),'2':T('К итогу')})))}
      ${field('Слот',select('attributes.'+i+'.slot',{mainhand:T('Основная рука'),offhand:T('Вторая рука'),head:T('Голова'),chest:T('Грудь'),legs:T('Ноги'),feet:T('Ступни'),any:T('Любой')}))}
    </div>`).join('');
    place('Атрибуты','<small>'+T('Заменяет базовые атрибуты предмета.')+'</small>'+attrs+add('attributes','Добавить атрибут'),d.attributes.length);
  }
  const model=ver(1,14)?field('Custom Model Data',number('model',-2147483648,2147483647,'placeholder="0"')):'';
  const uiMods=modern?pair(field('Блеск',select('glint',{'':T('По умолчанию'),on:T('Включён'),off:T('Выключен')})),field('Редкость',select('rarity',{'':T('По умолчанию'),common:T('Обычная'),uncommon:T('Необычная'),rare:T('Редкая'),epic:T('Эпическая')}))):'';
  const rawKeys=Object.fromEntries(f.data_component_type.map(k=>[k,k]));
  const advanced=d.components.map((e,i)=>`<div class="studio-sub">
    ${pair(field('Компонент',select('components.'+i+'.key',rawKeys)),remove('components',i))}
    ${field('SNBT',textarea('components.'+i+'.value',16000,'{}'))}</div>`).join('');
  place('Дополнительно',model+uiMods+field(modern?'NBT · custom_data':'Данные NBT',textarea('raw',16000,'{key:"value"}'))+(modern?advanced+add('components','Data Components'):''));
  node('#studio-controls').innerHTML=sections.join('');
  node('#studio-controls').scrollTop=last;
  node('#give-count').value=d.count;node('#give-count').max=chosen.stack*100;
  preview();showError('');
}


function preview(){
  const d=draft;
  const styles=['color:'+(d.colored&&d.name&&/^#[a-f0-9]{6}$/i.test(d.color)?d.color:'inherit'),d.bold?'font-weight:750':'',d.italic?'font-style:italic':'','text-decoration:'+(d.underlined?'underline ':'')+(d.strikethrough?'line-through':'')];
  const details=d.enchants.map(e=>meta.enchantTypes[e.key]+' '+e.level);
  if(d.potion)details.push(meta.potionTypes[d.potion]);
  if(d.effects.length)details.push(...d.effects.map(e=>meta.effectTypes[e.key]+' '+e.level+' · '+e.seconds+' '+T('с','s')));
  if(d.contents.length)details.push(T('Содержимое')+' × '+d.contents.length);
  if(d.unbreakable)details.push(T('Неразрушимость'));
  if(d.left)details.push(d.left+' / '+meta.durability);
  if(d.bookTitle)details.push(d.bookTitle);
  if(d.owner)details.push(d.owner);
  if(d.tintEnabled||d.explode)details.push(d.tintEnabled?d.tint:d.explosionColor);
  const glow=d.glint==='on'||d.glint!=='off'&&d.enchants.length;
  node('#item-preview').innerHTML=`<div class="itemshot ${glow?'glint':''}">${picture(chosen)}<b>${esc(d.count)}</b></div>
    <div><h3 style="${styles.join(';')}">${esc(d.name.trim()||chosen.label)}</h3><code>${esc(chosen.id)}</code>
    ${details.length?'<div class="selected-details">'+esc(details.join(' · '))+'</div>':''}
    ${d.lore.trim()?'<div class="item-lore">'+esc(d.lore)+'</div>':''}</div>`;
  const raw=node('#stack-command');
  try{raw.textContent=recipient?makeGive(recipient,d,catalog.version,meta):compile(d,catalog.version,meta)+' '+int(d.count,1,meta.stack*100)}
  catch(e){raw.textContent=e.message}
}
function valid(requirePlayer=false){
  const invalid=root.querySelector('input:invalid,textarea:invalid');
  if(invalid){const section=invalid.closest('details');if(section)section.open=true;invalid.reportValidity();return false}
  try{
    compile(draft,catalog.version,meta);
    int(draft.count,1,meta.stack*100);
    if(requirePlayer)guard(st.online.includes(recipient)&&st.managed&&st.ready,'Выберите игрока','Select a connected player.');
    return true;
  }catch(e){showError(e.message);return false}
}
function saveTemplate(){
  if(!valid())return;
  modal(T('Сохранить шаблон'),field('Название шаблона',`<input id="studio-title" name="title" maxlength="64" autocomplete="off" value="${esc((draft.name.trim()||chosen.label).slice(0,64))}">`),
    btn('agree',T('Сохранить'),'save','primary'),()=>{
      const title=document.getElementById('studio-title');
      if(!title.value.trim()){title.required=true;title.reportValidity();return}
      const saved=presets();
      saved.unshift({title:title.value.trim(),draft});
      try{
        localStorage.setItem(keyName(),JSON.stringify(saved));
        document.getElementById('dialog').close();toast(T('Шаблон сохранён'));
        if(mode==='templates')renderGrid();
      }catch{title.setCustomValidity(T('Освободите место, удалив старые шаблоны.','Delete some old presets to free up space.'));title.reportValidity()}
    });
}
function append(list){
  const entries=draft[list];
  let obj;
  if(list==='enchants'){
    const key=Object.keys(meta.enchantTypes).find(k=>!entries.some(e=>e.key===k));
    if(!key)return;
    obj={key,level:catalog.facts.enchantments[key][0]};
  }else if(list==='attributes')obj={key:'attack_damage',amount:1,op:'0',slot:'mainhand'};
  else if(list==='effects')obj={key:'speed',level:1,seconds:30,hidden:false};
  else if(list==='components')obj={key:'custom_data',value:'{}'};
  if(obj){entries.push(obj);renderFields();node('[data-list="'+list+'"][data-studio="append"]')?.scrollIntoView({block:'nearest'})}
}
function picker(term=''){
  const wrap=node('#inside-picker');wrap.hidden=false;
  if(!wrap.children.length){
    wrap.innerHTML=`<input name="container-search" type="search" id="inside-search" aria-label="${T('Предмет')}" placeholder="${T('Поиск по названию или ID…')}" autocomplete="off"><div class="mini-grid"></div>`;
    wrap.querySelector('input').focus();
  }
  const matches=catalog.items.filter(i=>i.search.includes(normalize(term))&&(!meta.ammo||/^(?:arrow|firework_rocket|tipped_arrow|spectral_arrow)$/.test(i.key))&&(!chosen.key.endsWith('shulker_box')||!i.key.endsWith('shulker_box'))).slice(0,80);
  wrap.querySelector('.mini-grid').innerHTML=matches.map(i=>`<button type="button" title="${esc(i.label)}" aria-label="${esc(i.label)}" data-studio="insert" data-id="${esc(i.id)}">${picture(i)}</button>`).join('')||esc(T('Ничего не найдено'));
  wrap.scrollIntoView({block:'nearest'});
}
function updateOnline(){
  if(!root||!node('#recipient')||!chosen)return;
  const el=node('#recipient'),allowed=st.online.filter(name=>/^[A-Za-z0-9_]{1,16}$/.test(name));
  if(!allowed.includes(recipient))recipient='';
  const msg=!st.ready?T('Ожидание запуска сервера'):allowed.length?T('Выберите игрока'):T('Нет игроков в сети');
  const key=JSON.stringify([allowed,msg,recipient]);
  if(el.dataset.key!==key){
    el.dataset.key=key;
    el.innerHTML=`<option value="">${esc(msg)}</option>`+allowed.map(name=>`<option value="${esc(name)}">${esc(name)}</option>`).join('');
    el.value=recipient;el.disabled=!allowed.length||!st.ready;preview();
  }
  const give=node('[data-studio=give]');give.disabled=!recipient||!st.ready||!st.managed||!!task;
  give.title=give.disabled?msg:'';
}
window.updateItems=updateOnline;
function change(e){
  const input=e.target,path=input.dataset.draft;
  if(input.id==='item-search'){find=input.value;index=0;renderGrid()}
  if(input.id==='inside-search')picker(input.value);
  if(input.id==='item-category'){group=input.value;index=0;renderGrid()}
  if(input.id==='recipient'){recipient=input.value;updateOnline()}
  if(!path)return;
  set(path,input.type==='checkbox'?input.checked:input.value);
  if(path==='flight')draft.flightEdited=true;
  const auto={tint:'tintEnabled',color:'colored',explosionShape:'explode',explosionColor:'explode',trail:'explode',twinkle:'explode'}[path];
  if(auto){draft[auto]=true;node('[data-draft="'+auto+'"]').checked=true}
  if(path.startsWith('enchants.')&&path.endsWith('.key')){
    const level=path.replace('.key','.level'),max=catalog.facts.enchantments[input.value][0];
    set(level,max);node('[data-draft="'+level+'"]').value=max;
  }
  if(path==='left'){const summary=input.closest('details').querySelector('em');if(summary)summary.textContent=(input.value||meta.durability)+' / '+meta.durability}
  showError('');preview();
}
async function clickStudio(e){
  const a=e.target.closest('button[data-studio]');
  if(!a||a.disabled)return;
  const data=a.dataset,n=Number(data.index);
  switch(data.studio){
    case 'pick':choose(data.id,data.index!==''?presets()[n].draft:null);root.classList.add('picked');break;
    case 'catalog':case 'templates':
      mode=data.studio;index=0;find='';group='all';
      node('#item-category').value='all';node('#item-search').value='';
      root.querySelectorAll('.studio-tabs button').forEach(b=>b.setAttribute('aria-pressed',String(b===a)));
      renderGrid();break;
    case 'back':root.classList.remove('picked');node('[aria-pressed=true][data-id]')?.focus();break;
    case 'prev':index--;renderGrid();break;
    case 'next':index++;renderGrid();break;
    case 'reset':choose(chosen.id);break;
    case 'append':append(data.list);break;
    case 'remove':draft[data.list].splice(n,1);renderFields();break;
    case 'inside':picker();break;
    case 'insert':{
      const used=new Set(draft.contents.map(item=>Number(item.slot)));
      let slot=1;while(used.has(slot))slot++;
      if(slot<=meta.slots)draft.contents.push({slot,id:data.id,count:1});
      renderFields();break;
    }
    case 'save':saveTemplate();break;
    case 'delete':{
      const saved=presets();
      ask(T('Удалить этот шаблон?'),saved[n].title+'. '+T('Предметы в игре останутся без изменений.'),T('Удалить'),()=>{
        saved.splice(n,1);localStorage.setItem(keyName(),JSON.stringify(saved));renderGrid();toast(T('Шаблон удалён'));
      },true);break;
    }
    case 'give':{
      if(!valid(true))return;
      a.disabled=true;
      try{await command(makeGive(recipient,draft,catalog.version,meta))}
      finally{updateOnline()}
      break;
    }
    case 'copy-stack':if(valid())toast(await request('copy',{text:node('#stack-command').textContent}));break;
    case 'fetch':
      ask(T('Загрузить из Mojang'),T('Скачать официальный клиент и языковые ресурсы для каталога '+st.version+'? Игра не запустится.','Download the official client and language assets for '+st.version+'? The game will not run.'),T('Загрузить из Mojang'),()=>window.renderItems(root.parentNode,recipient,true));break;
    case 'retry':return window.renderItems(root.parentNode,recipient);
  }
}
function layout(){
  root.innerHTML=`<section class="card studio-browser">
    <div class="studio-tabs">${action('catalog','Каталог','board','','aria-pressed="true"')}${action('templates','Шаблоны','save','','aria-pressed="false"')}<span id="item-count"></span></div>
    <div class="studio-search"><label class="search">${icon('search',16)}<input type="search" name="search" id="item-search" placeholder="${T('Поиск по названию или ID…')}" aria-label="${T('Поддерживаются русские и английские названия')}" autocomplete="off" value="${esc(find)}"></label>
      <select aria-label="${T('Все категории')}" name="categories" id="item-category">${options(Object.fromEntries(Object.entries(categories).filter(([k])=>k==='all'||catalog.items.some(i=>i.groups.includes(k))).map(([k,t])=>[k,T(t)])),group)}</select></div>
    <div id="tile-list"></div>
    <div class="studio-pages"><small>Minecraft ${esc(catalog.version)}</small>${miniBtn('prev','Предыдущая страница','right')}<span id="items-page"></span>${miniBtn('next','Следующая страница','right')}</div>
  </section>
  <section class="card studio-editor">
    <div class="studio-top">${miniBtn('back','Вернуться к каталогу','arrow')}<h2>${T('Свойства предмета')}</h2>${miniBtn('reset','Сбросить','refresh')}${miniBtn('save','Сохранить шаблон','save')}</div>
    <div id="item-preview"></div>
    <div id="studio-controls"></div>
    <div class="studio-give">
      <details class="studio-command"><summary>${T('Показать команду')}${icon('chevron',13)}</summary><div><code id="stack-command"></code>${miniBtn('copy-stack','Копировать','copy')}</div></details>
      <div id="item-error" role="alert" hidden></div>
      ${pair(field('Игрок','<select name="recipient" id="recipient"></select>'),field('Количество','<input type="number" step="1" min="1" required name="count" id="give-count" data-draft="count" autocomplete="off">','narrow'))}
      ${action('give','Выдать','send','primary','disabled')}
    </div>
  </section>`;
  node('#item-search').value=find;
  renderGrid();choose(chosen?.id||catalog.items[0].id,draft);
  updateOnline();
}
window.renderItems=async function(box,playerName='',download=false){
  const part=++revision,version=st.version;
  box.innerHTML='<div class="item-studio"><div class="splash"><i class="spinner"></i>'+T('Собираем каталог из файлов Minecraft…')+'</div></div>';
  root=box.firstElementChild;
  root.onclick=clickStudio;
  root.oninput=change;
  root.onchange=e=>{if(e.target.tagName==='SELECT'&&e.target.dataset.draft&&get(e.target.dataset.draft)!==e.target.value)change(e)};
  recipient=playerName||recipient;
  try{
    const data=await request('itemsCatalog',download?{download:true,confirm:version}:{});
    if(part!==revision||!root.isConnected||version!==st.version)return;
    if(data.missing){
      root.innerHTML=`<div class="card splash">${icon('box',36)}<h2>${T('Не найден клиент нужной версии')} · ${esc(version)}</h2>${action('fetch','Загрузить из Mojang','download','primary')}</div>`;return;
    }
    const changeData=!catalog||data.key!==catalog.id||catalog.lang!==window.language;
    if(changeData){
      const old=catalog;
      catalog=initCatalog(data);
      if(!old||old.id!==catalog.id){draft=null;chosen=null;index=0;find='';group='all';}
    }
    mode='catalog';
    layout();
    if(!catalog.russian&&!english())toast('В файлах клиента нет русского перевода. Доступны английские названия и ID.');
    if(catalog.failures.length)toast(T('Не удалось прочитать некоторые моды.','Some mod assets could not be read.'),true);
  }catch(e){
    if(part!==revision||!root.isConnected)return;
    root.innerHTML=`<div class="card splash">${icon('warning',24)}<h2>${T('Каталог недоступен')}</h2><p>${esc(e.message)}</p>${action('retry','Повторить','refresh')}</div>`;
  }
};
})();
