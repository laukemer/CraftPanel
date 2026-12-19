'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {randomUUID,createHash}=require('node:crypto'),{spawn}=require('node:child_process'),{createInterface}=require('node:readline');
const {chromium}=require(process.env.PLAYWRIGHT_DIR||'playwright');
const panel=path.resolve(__dirname,'../panel'),root=fs.mkdtempSync(path.join(__dirname,'seedui23-')),server=path.join(root,'sandbox');
const registry=path.join(root,'CraftPanel','servers'),id=randomUUID().replaceAll('-',''),rec=path.join(registry,id+'.json');
const record={id,path:server,name:'Seed QA',core:'Vanilla',version:'26.4',major:25,port:39564,heap:2,legacy:false,jar:'server.jar',java:'',argFile:''};
const props=path.join(server,'server.properties'),dat=path.join(server,'world','level.dat');
fs.mkdirSync(registry,{recursive:true});fs.mkdirSync(path.dirname(dat),{recursive:true});
fs.writeFileSync(dat,'fixture');fs.writeFileSync(rec,JSON.stringify(record));
fs.writeFileSync(props,'level-name=world\nlevel-seed=42\nserver-ip=127.0.0.1\nserver-port=39564\nhardcore=true\n');
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./Bridge.ps1'],{cwd:panel,windowsHide:true,env:{...process.env,PSModulePath:path.join(process.env.SystemRoot,'System32/WindowsPowerShell/v1.0/Modules'),LOCALAPPDATA:root}});
const q=[];ps.stderr.on('data',d=>console.log(d.toString().slice(0,250)));
createInterface({input:ps.stdout}).on('line',line=>q.shift()(JSON.parse(line)));
function invoke(data){return new Promise(done=>{q.push(done);ps.stdin.write(JSON.stringify({...data,sid:id})+'\n')})}
let browser;
(async()=>{
 console.log('Isolated QA',root);
 const catalog=await invoke({op:'seedCatalog'});assert(catalog.ok,catalog.error);
 const seeds=catalog.data.seeds,all=new Set();
 assert(seeds.length>100);
 const compatible=seeds.filter(s=>s.compatible);
 assert.equal(new Set(seeds.map(s=>s.seed)).size,seeds.length);
 assert.equal(new Set(seeds.map(s=>s.title)).size,seeds.length);
 assert(seeds.some(s=>s.versions[0].startsWith('a'))&&seeds.some(s=>s.versions[0].startsWith('b')));
 assert(seeds.some(s=>s.categories.includes('caves')&&s.points[0].y<0));
 for(const s of seeds){
  assert.equal(s.compatible,!s.historical&&s.versions.includes(record.version));
  assert(s.shader&&s.photos.length>=3&&s.photos.length<=6);
  assert.equal(s.cameras.length,s.photos.length);
  assert.equal(String(BigInt(s.seed)),s.seed);
  for(let i=1;i<=s.photos.length;i++){
   const pic=fs.readFileSync(path.join(panel,'ui','seeds',s.id+'-'+i+'.jpg'));
   const sha=createHash('sha256').update(pic).digest('hex');
   assert(!all.has(sha)&&pic.length>30000);all.add(sha);
  }
 }
 const first=seeds[0],plan={op:'seedPlan',mode:'new',seed:first.seed,name:'test23',catalogId:first.id};
 assert(!(await invoke({...plan,seed:'42'})).ok);
 fs.writeFileSync(rec,JSON.stringify({...record,version:'1.21.1'}));
 assert(!(await invoke(plan)).ok);
 assert((await invoke({op:'seedCatalog'})).data.seeds.every(s=>!s.compatible));
 fs.writeFileSync(rec,JSON.stringify(record));
 browser=await chromium.launch({executablePath:process.env.CHROME_PATH||'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--disable-background-networking']});
 const page=await browser.newPage({viewport:{width:1440,height:915}});
 page.setDefaultTimeout(12500);
 const errors=[];page.on('pageerror',e=>{errors.push(e.message);console.log(e.stack?.slice(0,380))});
 await page.route('**/*',route=>{
   const url=new URL(route.request().url()),file=url.pathname.slice(1);
   if(url.host!=='panel.example'||!/^(?:seeds\/)?[a-z0-9.-]+$/.test(file))return route.abort();
   return route.fulfill({path:path.join(panel,'ui',file)});
 });
 await page.exposeFunction('bridgeCall',async data=>{
   if(!['library','catalog','state','schema','seedCatalog','seedPlan','seedApply','serverConfig'].includes(data.op))return {ok:false,error:'Unavailable in isolated test'};
   const result=await invoke(data);
   if(!result.ok)console.log('Bridge',data.op,result.error);
   return result;
 });
 await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
 await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
 const click=async selector=>page.locator(selector).first().click();
 await click('.libraryCard [data-act="selectServer"]');
 await click('[data-page="seeds"]');
 await page.waitForSelector('.seed-card img.loaded');
 assert.equal(await page.locator('.seed-card').count(),compatible.length);
 for(const width of [1440,1024,768,375,1920]){
   await page.setViewportSize({width,height:915});
   await click('[data-seed-do=filters]');
   const overflow=await page.evaluate(()=>[...document.querySelectorAll('#page,#content,.seed-root,.seed-card,.seed-body,#seedFilters,.seed-toolbar')].filter(e=>e.scrollWidth>e.clientWidth+1).map(e=>[e.className,e.scrollWidth,e.clientWidth]));
   assert.deepEqual(overflow,[]);
   if([1440,375].includes(width))await page.screenshot({path:path.join(root,'seeds-'+width+'.png'),animations:'disabled'});
   await click('[data-seed-do=filters]');
 }
 await page.fill('[name=query]','-6757756256267079195');
 assert.equal(await page.locator('.seed-card').count(),1);
 await click('[data-seed-do=clear]');
 await click('[data-sid=cherry] [data-seed-do=favorite]');
 await click('[data-category=stars]');
 assert.equal(await page.locator('.seed-card').count(),1);
 assert.deepEqual(await page.evaluate(()=>JSON.parse(localStorage.getItem('craft.seeds.favorites'))),['cherry']);
 await click('[data-seed-do=random]');
 await page.waitForSelector('.seed-gallery');
 await click('.seed-gallery [data-seed-do=favorite]');
 await click('.seed-gallery [data-seed-do=exit]');
 assert.equal(await page.locator('.seed-card').count(),0);
 await click('[data-seed-do=clear]');
 await page.selectOption('[name=version]','a1.2.6');
 assert.equal(await page.locator('.seed-card').count(),seeds.filter(s=>s.versions.includes('a1.2.6')).length);
 assert(await page.locator('.seed-card [data-seed-do=apply]').first().isDisabled());
 await page.selectOption('[name=version]','');
 assert.equal(await page.locator('.seed-card').count(),seeds.length);
 for(const group of await page.locator('[data-category]').all()){
   if(await group.getAttribute('data-category')==='stars')continue;
   await group.click();assert(await page.locator('.seed-card').count()>0);
 }
 await click('[data-seed-do=clear]');
 await click('[data-seed-do=filters]');
 await page.selectOption('[name=order]','title');
 const names=await page.locator('.seed-card h2').allTextContents();
 assert.deepEqual(names,[...names].sort((a,b)=>a.localeCompare(b,'ru')));
 await click('[data-seed-do=clear]');
 for(const [key,value] of [['biome','Грибные поля'],['world','amplified'],['rating','100'],['rare','yes']]){
   await page.selectOption('[name='+key+']',value);
   const count=await page.locator('.seed-card').count();assert(count>0&&count<seeds.length);
   await click('[data-seed-do=clear]');
 }
 await page.setViewportSize({width:1330,height:910});
 await click('[data-seed-do=more]');await page.waitForSelector('.seed-view img.loaded');
 await click('[data-seed-do=next]');await page.waitForSelector('.seed-view img.loaded');
 await page.keyboard.press('ArrowLeft');await page.waitForSelector('.seed-view img.loaded');
 await page.screenshot({path:path.join(root,'detail.png'),animations:'disabled'});
 await click('[data-seed-do=zoom]');assert(await page.locator('.seed-view.zoom').count());
 await click('[data-seed-do=full]');await page.waitForSelector('.seed-stage:is(:fullscreen,.large)');
 await click('[data-seed-do=full]');await page.waitForSelector('.seed-stage:not(:fullscreen,.large)');
 await page.setViewportSize({width:375,height:815});
 assert(await page.locator('.seed-gallery').evaluate(el=>el.clientWidth>=el.scrollWidth-1));
 await page.screenshot({path:path.join(root,'mobile.png'),animations:'disabled'});
 await click('.seed-gallery [data-seed-do=apply]');
 assert.equal(await page.inputValue('#seedValue'),first.seed);
 await page.selectOption('#seedMode','replace');
 await click('[data-act=agree]');await page.waitForSelector('#proof');await page.keyboard.press('Escape');
 assert.equal(fs.readFileSync(dat,'utf8'),'fixture');
 await click('[data-seed-do=own]');await page.fill('#seedValue','мой мир');await click('[data-act=agree]');
 await page.waitForSelector('#proof');await page.keyboard.press('Escape');
 await click('[data-sid=isle] [data-seed-do=apply]');await click('[data-act=agree]');
 await page.fill('#proof','world_isle');await click('[data-act=agree]');
 await page.waitForSelector('#dialog .report');
 const outcome=await page.locator('#dialog').innerText();assert.match(outcome,/проверена/i);
 assert.match(fs.readFileSync(props,'utf8'),/level-seed=-6757756256267079195/);
 assert.equal(fs.readFileSync(dat,'utf8'),'fixture');
 assert.deepEqual(errors,[]);
 console.log('OK',seeds.length,'seeds',all.size,'unique photos, 5 layouts, live bridge, filters, gallery, manual, confirmation, backup and apply');
})().catch(e=>{console.error(e);process.exitCode=1}).finally(async()=>{if(browser)await browser.close();ps.stdin.end()});
