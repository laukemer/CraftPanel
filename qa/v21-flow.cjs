const path=require('path'),fs=require('fs'),assert=require('node:assert/strict'),{spawn}=require('child_process');
const root=path.resolve(__dirname,'..'),dir=path.join(root,'panel'),base=path.join(__dirname,'lab');
const {chromium}=require(process.env.USERPROFILE+'/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./Bridge.ps1'],{cwd:dir,windowsHide:true,env:{...process.env,PSModulePath:path.join(process.env.SystemRoot,'System32/WindowsPowerShell/v1.0/Modules'),LOCALAPPDATA:base}});
const q=[];ps.stderr.on('data',d=>console.log('PS',d.toString().slice(0,200)));
require('readline').createInterface({input:ps.stdout}).on('line',l=>{try{q.shift()(JSON.parse(l))}catch(e){console.error(l.slice(0,200))}});
function invoke(data){return new Promise(done=>{q.push(done);ps.stdin.write(JSON.stringify(data)+'\n')})}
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
   if(data.op==='appUpdate')return {ok:false,error:'Native updater is tested separately'};
   if(data.op==='pickNew')return {ok:true,data:path.join(base,'newServer')};
   if(data.op==='pickExisting')return {ok:true,data:path.join(base,'local2')};
   if(!['migrateCheck','packMeta','contentList','contentCheck','wizardMeta','library','catalog','state','schema','log','wizardMeta','wizardCheck','itemsCatalog','contentList','contentSearch','wizardBuilds','themeList','profile','packSearch','packInspect','packVersions','packMeta','netStatus','fileRead','fileList','inspect','attach','detach'].includes(data.op))throw Error('Unexpected request '+data.op);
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
 
 const check=async label=>{
   let bad=await page.evaluate(()=>[...document.querySelectorAll('main, .metric, .card, .item, .cardhead, .row, .fields,.facts, .user,.hero,.filters,.wz-steps,.wz-cover,.wz-gallery,.tileactions,header,.cp-choice,.cp-net,.cp-tiles,.pk-grid,.pk-tile,.cp-crumb,.cp-netmethods,.pk-filters,.eg-grid,.eg-choice')].filter(el=>el.clientWidth>0&&el.scrollWidth>el.clientWidth+4).map(el=>el.className+':'+el.scrollWidth+'/'+el.clientWidth));
   if(bad.length){console.log('Layout',label,bad);errors.push(label)}
 };
 const open=async name=>{await click('.libraryCard:has-text("'+name+'") [data-act=selectServer]');await page.waitForSelector('#title')};
 const go=async k=>page.evaluate(p=>go(p),k);
 await open('originalTest');await go('settings');await click('[data-act=group][data-name="Профили"]');
 await page.waitForSelector('#editor [name=View]');await snap('profiles');
 const original=await page.inputValue('#editor [name=View]'),changed=original==='31'?'30':'31';
 await page.locator('#editor [name=View]').fill(changed);
 await click('[data-act=group][data-name="Основные"]');
 await page.waitForSelector('dialog[open] [data-act=agree]');await click('#dialog [data-act=agree]');
 await page.waitForSelector('#editor [name=max-players]').catch(async e=>{console.log((await page.innerText('#toast')).slice(-250));throw e});
 await click('[data-act=group][data-name="Профили"]');assert.equal(await page.inputValue('#editor [name=View]'),changed);
 await page.locator('#editor [name=View]').fill(original);await page.keyboard.press('Escape');
 await click('#dialog [data-act=agree]');await page.waitForSelector('.cp-choice');
 await click('[data-act=group][data-name="Профили"]');assert.equal(await page.inputValue('#editor [name=View]'),original);
 await page.keyboard.press('Escape');await page.waitForSelector('.cp-choice');
 console.log('Legacy profile navigation, save, Escape and restore passed');
 await go('library');await open('Server Optimization QA');await go('files');await page.waitForSelector('[data-upgrade-pack]');
 await click('[data-upgrade-pack]');await page.waitForSelector('.pk-versions');await click('#dialog [data-act=close]');
 await go('library');await click('[data-act=packShelf]');await page.waitForSelector('.pk-tile');
 await page.waitForTimeout(650);await snap('packs');await check('packs');
 await page.locator('[name=query]').fill('Server Optimization');
 await page.locator('[name=version]').fill('26.3');
 await page.selectOption('[name=loader]','fabric');await page.selectOption('[name=sort]','downloads');
 await page.waitForSelector('.pk-tile:has-text("Server Optimization")');await page.waitForTimeout(300);
 for(const width of [1440,1024,768,375]){await page.setViewportSize({width,height:800});await check('pack'+width)}
 await page.setViewportSize({width:1420,height:885});await click('.pk-tile:has-text("Server Optimization")');
 await page.waitForSelector('.pk-versions button:not(:disabled)');await snap('pack-versions');
 await click('.pk-versions button:not(:disabled)');await page.waitForSelector('#dialog [data-act=agree]').catch(async e=>{console.log(await page.innerText('#dialog'));throw e});
 await click('#dialog [data-act=agree]');await page.waitForSelector('[name=pickedBuild]');
 assert.equal(await page.inputValue('[name=version]'),'26.3');
 assert.equal(await page.inputValue('[name=core]'),'Fabric');assert.ok(await page.inputValue('[name=pickedBuild]'));
 await click('[data-wz=folder]');await click('[data-wz=next]');await page.waitForSelector('[name=game]');
 console.log('Modpack shelf, update panel, filtering, versions and loader passed');
 if(errors.length)throw Error('Failures: '+errors.join(', '));
})().catch(err=>{console.error(err.message,err.stack?.slice(0,320));process.exitCode=1}).finally(async()=>{ps.stdin.end();if(browser)await browser.close()});
