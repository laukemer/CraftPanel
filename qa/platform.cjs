const path=require('path'),fs=require('fs'),assert=require('node:assert/strict'),{spawn}=require('child_process');
const root=path.resolve(__dirname,'..'),dir=path.join(root,'panel'),base=path.join(__dirname,'lab');
const {chromium}=require(process.env.USERPROFILE+'/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./Bridge.ps1'],{cwd:dir,windowsHide:true,env:{...process.env,PSModulePath:path.join(process.env.SystemRoot,'System32/WindowsPowerShell/v1.0/Modules'),LOCALAPPDATA:base}});
const q=[];ps.stderr.on('data',d=>console.log('PS',d.toString().slice(0,200)));
require('readline').createInterface({input:ps.stdout}).on('line',l=>{try{q.shift()(JSON.parse(l))}catch(e){console.error(l.slice(0,200))}});
function invoke(data){return new Promise(done=>{q.push(done);ps.stdin.write(JSON.stringify(data)+'\n')})}
const native=spawn(path.join(root,'lib','ReleaseTest.exe'),['bridge',path.join(base,'CraftPanel')],{cwd:dir,windowsHide:true});
const upstream=[];require('readline').createInterface({input:native.stdout}).on('line',l=>upstream.shift()(JSON.parse(l).data));
function appOperation(data){return new Promise(done=>{upstream.push(done);native.stdin.write(JSON.stringify(data)+'\n')})}
let browser;
(async()=>{
 browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--disable-background-networking']});
 const page=await browser.newPage({viewport:{width:1420,height:885}});
 page.setDefaultTimeout(18000);
 const errors=[];
 page.on('pageerror',e=>{errors.push(e.message);console.log('PAGE ERROR',e.message,e.stack?.slice(0,330))});
 page.on('console',m=>{if(m.type()==='error')console.log(m.text().slice(0,230))});
 await page.route('**/*',route=>{
   const url=new URL(route.request().url()),file=path.basename(url.pathname);
   if(url.host==='items.example' && /^\/[a-f0-9]+\/[\w.-]+\.png$/.test(url.pathname))return route.fulfill({path:path.join(base,'CraftPanel/Items',url.pathname)});
   if(['cdn.modrinth.com','mediafilez.forgecdn.net','media.forgecdn.net'].includes(url.host))return route.continue();
   if(url.host!=='panel.example'||!/^[a-z.]+$/.test(file))return route.abort();
   if(!fs.existsSync(path.join(dir,'ui',file))&&process.env.PARTIAL_UI)return route.abort();
   return route.fulfill({path:path.join(dir,'ui',file)});
 });
 await page.exposeFunction('bridgeCall',async data=>{
   if(data.op==='appUpdate')return {ok:true,data:await appOperation(data)};
   if(data.op==='pickNew')return {ok:true,data:path.join(base,'newServer')};
   if(data.op==='pickExisting')return {ok:true,data:path.join(base,'local2')};
   if(!['migrateCheck','packMeta','contentList','contentCheck','wizardMeta','library','catalog','state','schema','log','wizardMeta','wizardCheck','itemsCatalog','contentList','contentSearch','wizardBuilds','themeList','packSearch','packVersions','packMeta','netStatus','fileRead','fileList','inspect','attach','detach'].includes(data.op))throw Error('Unexpected request '+data.op);
   if(['attach','detach'].includes(data.op))throw Error('No test write '+data.op);
   const answer=await invoke(data);
   if(!answer.ok)console.log('Bridge',data.op,answer.error?.slice(0,190));
   return answer;
 });
 await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
 await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
 const snap=async name=>page.screenshot({path:path.join(__dirname,'v21-'+name+'.png'),animations:'disabled'});
 const click=async selector=>page.locator(selector).first().click();
 await page.waitForSelector('.libraryCard');
 await snap('library');
 const check=async label=>{
   let bad=await page.evaluate(()=>[...document.querySelectorAll('main, .metric, .card, .item, .cardhead, .row, .fields,.facts, .user,.hero,.filters,.wz-steps,.wz-cover,.wz-gallery,.tileactions,header,.cp-choice,.cp-net,.cp-tiles,.pk-grid,.pk-tile,.cp-crumb,.cp-netmethods,.pk-filters,.eg-grid,.eg-choice')].filter(el=>el.clientWidth>0&&el.scrollWidth>el.clientWidth+4).map(el=>el.className+':'+el.scrollWidth+'/'+el.clientWidth));
   if(bad.length){console.log('Layout',label,bad);errors.push(label)}
 };
 await click('[data-act=createServer]');
 await page.waitForSelector('.cp-ways');await snap('ways');
 assert.equal(await page.locator('.cp-choice').count(),6);
 await click('[data-act=way][data-name=clean]');await page.waitForSelector('.eg-choice');await snap('clean');
 assert.equal(await page.locator('.eg-choice').count(),23);
 await click('[data-engine=Velocity]');assert.equal(await page.inputValue('[name=heap]'),'1');
 await click('[data-act=hubBack]');await click('[data-act=agree]');
 await page.waitForSelector('.cp-ways');
 await page.evaluate(()=>chooseWay('templates'));
 await page.waitForSelector('.wz-cover').catch(async e=>{console.log((await page.locator('#page').innerText()).slice(-250));throw e});
 assert.equal(await page.locator('.wz-cover').count(),14);await snap('wizard');
 await click('[data-i="0"]');await click('[data-wz=folder]');await click('[data-wz=next]');
 await page.waitForSelector('[name=game]').catch(async e=>{console.log((await page.locator('#page').innerText()).slice(-350));throw e});
 await click('[data-wz=next]');await page.waitForSelector('[name=eula]');await click('[data-wz=next]');
 assert.ok((await page.innerText('#wzError')).includes('EULA'));
 await snap('confirm');
 await page.evaluate(()=>go("updates"));
 await page.waitForSelector('#upChannel');
 await page.locator('#upPeriod').selectOption('0');
 for(const width of [375,768,1024,1440,1920]){
   await page.setViewportSize({width,height:880});await check('updates'+width);
   if([1440,375].includes(width))await snap('updates'+width);
 }
 await page.evaluate(()=>go('about'));await page.waitForSelector('.up-about');await snap('about');
 await page.keyboard.press('Escape');await page.waitForSelector('.libraryCard');
 await page.setViewportSize({width:1420,height:885});
 await click('nav [data-page=library]');
 await click('.libraryCard:has-text("Lab 1") [data-act=selectServer]');await page.waitForSelector('#title');
 await snap('home');
 const go=async k=>page.evaluate(p=>go(p),k);
 await go('settings');await click('[data-act=group][data-name="Основные"]');
 const control=page.locator('#editor input[type=number]').first();await control.fill('9');assert.ok(await page.evaluate(()=>isDirty()));
 await page.keyboard.press('Escape');await page.waitForSelector('dialog[open]');
 await click('#dialog [data-act=close]');assert.equal(await control.inputValue(),'9');
 await click('[data-act=settingsBack]');await click('[data-act=abandon]');await page.waitForSelector('.cp-choice');
 await go('network');await page.waitForSelector('.cp-netmethods');await click('[data-network=direct]');assert.equal(await page.locator('input[name=duck]').count(),1);
 await snap('network');
 await go('files');await page.waitForSelector('#fileFilter');await snap('files');
 const widths=[1440,1024,768,375,1920];
 let screens=0;
 for(const width of widths){
   await page.setViewportSize({width,height:width===375?812:width===1024?700:900});
   for(const name of ['home','settings','console','players','logs','copies','world','files','automation','network']){
     await go(name);if(name==='network')await page.waitForSelector('.cp-netmethods');else if(name==='files')await page.waitForSelector('#fileFilter');else await page.waitForTimeout(95);
     if(width===1440&&['copies','automation','settings'].includes(name))await snap(name);
     if(name==='console')assert.equal(await page.locator('[data-command="time query minecraft:day"]').count(),1);
     await check(name+width);
     if((width===375&&['home','world'].includes(name))||(width===1024&&name==='home'))await snap(name+width);
     screens++;
   }
 }
 await page.setViewportSize({width:1420,height:885});
 await go('items');await page.waitForTimeout(3600);await snap('items');
 await go('home');await click('[data-act=theme]');await snap('light');
 await go('library');await click('[data-act=language]');await page.waitForSelector('.libraryCard');
 await page.waitForTimeout(500);await snap('english');assert.equal(await page.innerText('h1'),'My servers');
 await click('[data-act=createServer]');await page.waitForSelector('.cp-ways');
 for(const width of widths){await page.setViewportSize({width,height:800});await check('wizard'+width);if(width===375)await snap('mobile');screens++}
 await click('[data-act=way][data-name=clean]');await page.waitForSelector('.eg-grid');
 for(const width of widths){await page.setViewportSize({width,height:800});await check('clean'+width);screens++}
 console.log('Layouts checked',screens,'templates 14, EULA gate, EN, themes OK');
 if(errors.length)throw Error('Failures: '+errors.join(', '));
})().catch(err=>{console.error(err.message,err.stack?.slice(0,320));process.exitCode=1}).finally(async()=>{native.stdin.end();ps.stdin.end();if(browser)await browser.close()});
