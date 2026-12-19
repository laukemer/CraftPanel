const root=require('path').resolve(__dirname,'..'),path=require('path'),fs=require('fs'),assert=require('node:assert/strict');
const {chromium}=require(process.env.USERPROFILE+'/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
const payload=JSON.parse(fs.readFileSync(path.join(__dirname,'items/payload.json'),'utf8'));
let browser;
(async()=>{
 browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--disable-background-networking']});
 const p=await browser.newPage({viewport:{width:1440,height:875}});
 p.setDefaultTimeout(4500);
 const errors=[];
 p.on('pageerror',e=>{errors.push(e.message);console.log('PAGE ERROR',e.message,e.stack?.slice(0,200))});
 p.on('console',m=>{if(m.type()==='error')console.log(m.text().slice(0,170))});
 await p.route('**/*',route=>{
   const url=new URL(route.request().url()),file=path.basename(url.pathname);
   if(url.host==='items.example'&&/^\d+\.png$/.test(file))return route.fulfill({path:path.join(process.env.LOCALAPPDATA,'CraftPanel/Items',payload.key,file)});
   if(url.host!=='panel.example'||!/^[a-z.]+$/.test(file))return route.abort();
   const local=path.join(root,'panel/ui',file);
   if(file==='app.js'){
      return route.fulfill({contentType:'text/javascript',body:fs.readFileSync(local,'utf8').split("window.addEventListener('DOMContentLoaded'")[0]});
   }
   if(file==='index.html'){
      return route.fulfill({contentType:'text/html',body:fs.readFileSync(local,'utf8').replace(/^(?:<script src="(?:desktop|wizard|locale|content)\.js".*|<link rel="stylesheet" href="(?:content|wizard)\.css".*)$/gm,'')});
   }
   return route.fulfill({path:local});
 });
 await p.exposeFunction('payload',async()=>payload);
 await p.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
 await p.evaluate(async()=>{
    st={version:'26.4',ready:true,online:['Frost'],managed:true,ops:[],known:[],bans:[],whitelist:[]};page='items';window.language='ru';
    window.lastGive='';
    request=async op=>op==='itemsCatalog'?window.payload():null;
    command=async txt=>window.lastGive=txt;
    $('#nav').innerHTML=navMarkup();
    $('h1').textContent='Предметы';
    await window.renderItems($('#page'),'Frost');
 });
 const snap=async name=>p.screenshot({path:path.join(__dirname,'items/'+name+'.png'),animations:'disabled'});
 await p.waitForSelector('#item-preview img').catch(async e=>{console.log((await p.locator('#page').innerText()).slice(0,350));throw e});
 await p.waitForTimeout(150);
 await snap('screen');
 assert.equal(await p.locator('.itemcell img').count(),72);
 assert.ok(await p.evaluate(()=>[...document.querySelectorAll('.itemcell img')].every(i=>i.naturalWidth)));
 const field=k=>p.locator('[data-draft="'+k+'"]');
 const action=k=>p.locator('[data-studio="'+k+'"]').first().click();
 const section=k=>p.locator('[data-section="'+k+'"] summary').click();
 const search=s=>p.fill('#item-search',s);
 for(const term of ['алмазный меч','Diamond Sword','minecraft:diamond_sword']){
   await search(term);assert.equal(await p.locator('.itemcell').count(),1);
 }
 await search('');
 await section('Зачарования');
 await p.locator('[data-list="enchants"]').click();await field('enchants.0.key').selectOption('sharpness');
 await section('Название и описание');
 await field('name').fill('Лунный свет');await field('colored').check();
 await action('give');
 assert.ok((await p.evaluate(()=>window.lastGive)).includes('minecraft:sharpness'));
 await action('save');await p.locator('#dialog [data-act="agree"]').click();await action('templates');assert.equal(await p.locator('.itemcell').count(),1);
 await action('catalog');await search('зелье');await p.locator('[data-id="minecraft:potion"]').click();
 await section('Зелье');await field('potion').selectOption('healing');await action('give');
 assert.ok((await p.evaluate(()=>window.lastGive)).includes('minecraft:healing'));
 await search('shulker_box');await p.locator('[data-id="minecraft:shulker_box"]').click();
 await section('Содержимое');await action('inside');await p.fill('#inside-search','Алмазный меч');await action('insert');await action('give');
 assert.ok((await p.evaluate(()=>window.lastGive)).includes('minecraft:container'));
 await search('');await p.locator('[data-id="minecraft:diamond_sword"]').click();
 for(const width of [1440,1024,768,375,1920]){
   await p.setViewportSize({width,height:width===375?790:840});await p.waitForTimeout(80);
   const bad=await p.evaluate(()=>[...document.querySelectorAll('.item-studio, .studio-tabs, .studio-browser, .studio-top, .studio-give, .studio-pair, #tile-list, .studio-editor, .studio-field')].filter(el=>el.clientWidth>0&&el.scrollWidth>el.clientWidth+3).map(el=>el.className+':'+el.scrollWidth+'/'+el.clientWidth));
   if(bad.length){console.log(width,bad);errors.push('overflow '+width)}
   if(width===375||width===1024)await snap('screen'+width);
 }
 await p.evaluate(async()=>{window.language='en';await window.renderItems($('#page'))});
 assert.equal(await p.locator('#item-preview h3').textContent(),'Diamond Sword');
 await p.evaluate(()=>{st.online=[];window.updateItems()});
 assert.ok(await p.locator('[data-studio="give"]').isDisabled());
 assert.equal(errors.length,0);
 console.log('5 layouts, 3 searches, 3 give actions, preset, 72 images, EN, offline state passed.');
})().catch(err=>{console.error(err.message,err.stack?.slice(0,350));process.exitCode=1}).finally(async()=>{if(browser)await browser.close()});
