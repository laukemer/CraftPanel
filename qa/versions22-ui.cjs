const path=require('path'),fs=require('fs'),assert=require('node:assert/strict'),{spawn}=require('child_process');
const root=path.resolve(__dirname,'..'),dir=path.join(root,'panel'),base=path.join(__dirname,'versions22-lab');
const {chromium}=require(process.env.USERPROFILE+'/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./Bridge.ps1'],{cwd:dir,windowsHide:true,env:{...process.env,PSModulePath:path.join(process.env.SystemRoot,'System32/WindowsPowerShell/v1.0/Modules'),LOCALAPPDATA:base}});
const q=[];ps.stderr.on('data',d=>console.log('PS',d.toString().slice(0,200)));
require('readline').createInterface({input:ps.stdout}).on('line',l=>{try{q.shift()(JSON.parse(l))}catch(e){console.error(l.slice(0,200))}});
function invoke(data){return new Promise(done=>{q.push(done);ps.stdin.write(JSON.stringify(data)+'\n')})}
let browser;
(async()=>{
 browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--disable-background-networking']});
 const page=await browser.newPage({viewport:{width:1420,height:885}});
 page.setDefaultTimeout(35000);
 const errors=[];
 page.on('pageerror',e=>{errors.push(e.message);console.log('PAGE ERROR',e.message,e.stack?.slice(0,330))});
 page.on('console',m=>{if(m.type()==='error')console.log(m.text().slice(0,230))});
 await page.route('**/*',route=>{
   const url=new URL(route.request().url()),file=path.basename(url.pathname);
   if(url.host==='items.example' && /^\/[a-f0-9]+\/[\w.-]+\.png$/.test(url.pathname))return route.fulfill({path:path.join(base,'CraftPanel/Items',url.pathname)});
   if(['cdn.modrinth.com','mediafilez.forgecdn.net','media.forgecdn.net'].includes(url.host))return route.continue();
   if(url.host!=='panel.example'||!/^[a-z0-9.-]+$/.test(file))return route.abort();
   if(!fs.existsSync(path.join(dir,'ui',file))&&process.env.PARTIAL_UI)return route.abort();
   return route.fulfill({path:path.join(dir,'ui',file)});
 });
 await page.exposeFunction('bridgeCall',async data=>{
   if(data.op==='appUpdate')return {ok:false,error:'Native updater is tested separately'};
   if(data.op==='pickNew')return {ok:true,data:path.join(base,'newServer')};
   if(data.op==='pickExisting')return {ok:true,data:path.join(base,'local2')};
   if(!['migrateCheck','packMeta','contentList','contentCheck','wizardMeta','library','appInfo','appUpdates','catalog','state','schema','log','wizardMeta','wizardCheck','itemsCatalog','contentList','contentSearch','wizardBuilds','themeList','packSearch','packVersions','packMeta','netStatus','fileRead','fileList','inspect','attach','detach'].includes(data.op))return {ok:false,error:'Disabled in this QA session'};
   if(['attach','detach'].includes(data.op))throw Error('No test write '+data.op);
   const answer=await invoke(data);
   if(!answer.ok)console.log('Bridge',data.op,answer.error?.slice(0,190));
   return answer;
 });
 await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
 await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
 const snap=async name=>page.screenshot({path:path.join(__dirname,'versions22-'+name+'.png'),animations:'disabled'});
 const click=async selector=>page.locator(selector).first().click();
 await page.waitForSelector('[data-act=createServer]');
 await snap('library');
 const check=async label=>{
   let bad=await page.evaluate(()=>[...document.querySelectorAll('main, .metric, .card, .item, .cardhead, .row, .fields,.facts, .user,.hero,.filters,.wz-steps,.wz-cover,.wz-gallery,.tileactions,header,.cp-choice,.cp-net,.cp-tiles,.pk-grid,.pk-tile,.cp-crumb,.cp-netmethods,.pk-filters,.eg-grid,.eg-choice,.eg-versions,.eg-selects,.eg-tools,.eg-meta')].filter(el=>el.clientWidth>0&&el.scrollWidth>el.clientWidth+4).map(el=>el.className+':'+el.scrollWidth+'/'+el.clientWidth));
   if(bad.length){console.log('Layout',label,bad);errors.push(label)}
 };
 await click('[data-act=createServer]');
 await page.waitForSelector('.cp-ways');await snap('ways');
 assert.equal(await page.locator('.cp-choice').count(),6);
 await click('[data-act=way][data-name=clean]');await page.waitForSelector('.eg-choice');await snap('clean');
 assert.equal(await page.locator('.eg-choice').count(),23);

 const loaded=async()=>page.waitForFunction(()=>document.querySelector('[data-wz=next]')?.disabled===false&&document.querySelector('[name=version]')?.value);
 const choose=async(key,value)=>{await page.selectOption('[name='+key+']',value);await loaded()};
 const inspect=async name=>{await page.locator('.eg-versions').evaluate(el=>el.scrollIntoView({block:'center'}));await snap(name);await check(name)};
 await loaded();
 assert.ok((await page.locator('[name=version] option').count())>20);
 await choose('version','1.21.1');
 assert.equal(await page.inputValue('[name=pickedBuild]'),'1.21.1');
 await page.fill('#egQuery','yyyyy');assert.ok(await page.isDisabled('[data-wz=next]'));
 await page.fill('#egQuery','');await loaded();
 await click('[data-wz=latest]');await loaded();assert.notEqual(await page.inputValue('[name=version]'),'1.21.1');
 await click('[data-engine=Fabric]');await loaded();
 assert.ok((await page.inputValue('[name=pickedBuild]')).length>0);
 await click('#egExperimental');await loaded();
 assert.ok((await page.locator('[name=version] option').count())>50);
 await choose('version','26.4.1-rc-4');await inspect('pre');
 await click('#egExperimental');await loaded();assert.ok(!(await page.inputValue('[name=version]')).includes('-'));
 await click('[data-engine=Paper]');
 assert.ok(await page.isDisabled('[data-wz=next]'));
 if(process.env.PAPER_CONTACT){
   await page.fill('[name=contact]',process.env.PAPER_CONTACT);await loaded();
   await choose('version','1.21.1');
   assert.ok((await page.locator('[name=pickedBuild] option').count())>10);
   await choose('version','1.21.4');
   await choose('pickedBuild','231');
   await inspect('paper');
   await click('[data-engine=Vanilla]');await loaded();
   await click('[data-engine=Paper]');await loaded();
   assert.equal(await page.inputValue('[name=version]'),'1.21.4');
   await choose('pickedBuild','231');
   for(const width of [375,768,1024,1440,1920]){await page.setViewportSize({width,height:780});await inspect('paper'+width)}
   await click('[data-wz=folder]');await click('[data-wz=next]');await page.waitForSelector('[name=game]');
   await click('[data-wz=next]');await page.waitForSelector('[name=major]');
   assert.equal(await page.inputValue('[name=major]'),'21');
   assert.ok((await page.innerText('.facts')).includes('231'));
   await click('[data-wz=back]');await click('[data-wz=back]');await loaded();
   assert.equal(await page.inputValue('[name=pickedBuild]'),'231');
 }
 await click('[data-engine=Vanilla]');await loaded();await click('[data-wz=builds]');await loaded();
 await page.evaluate(()=>chooseWay('templates'));await page.waitForSelector('.wz-cover');
 await click('[data-i="8"]');await loaded();
 assert.ok(await page.isDisabled('[name=version]'));
 await click('[data-wz=detachTheme]');await loaded();
 assert.ok(await page.isEnabled('[name=version]'));
 await choose('version','1.21.4');
 console.log('Version switching, search, stable, preview, memory, theme unlock and 5 responsive layouts OK');
 if(errors.length)throw Error('Failures: '+errors.join(', '));
})().catch(err=>{console.error(err.message,err.stack?.slice(0,320));process.exitCode=1}).finally(async()=>{ps.stdin.end();if(browser)await browser.close()});
