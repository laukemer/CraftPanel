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
   if(url.host!=='panel.example'||!/^[a-z.]+$/.test(file))return route.abort();
   return route.fulfill({path:path.join(dir,'ui',file)});
 });
 await page.exposeFunction('bridgeCall',async data=>{
   if(data.op==='appUpdate')return {ok:false,error:'Native updater is tested separately'};
   if(data.op==='pickNew')return {ok:true,data:path.join(base,'newServer')};
   if(data.op==='pickExisting')return {ok:true,data:path.join(base,'local2')};
   if(!['wizardBuilds','migrateCheck','packMeta','contentList','contentCheck','wizardMeta','library','catalog','state','schema','log','wizardMeta','wizardCheck','itemsCatalog','contentList','contentSearch','inspect','attach','detach','themeList','themeCreate','themeRemove'].includes(data.op))throw Error('Unexpected request '+data.op);
   if(['attach','detach'].includes(data.op))throw Error('No test write '+data.op);
   const answer=await invoke(data);
   if(!answer.ok)console.log('Bridge',data.op,answer.error?.slice(0,190));
   return answer;
 });
 await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
 await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
 const snap=async name=>page.screenshot({path:path.join(__dirname,'theme-'+name+'.png'),animations:'disabled'});
 const click=async selector=>page.locator(selector).first().click();
 await page.waitForSelector('.libraryCard');
 await snap('library');
 const check=async label=>{
   let bad=await page.evaluate(()=>[...document.querySelectorAll('main, .metric, .card, .item, .cardhead, .row, .fields,.facts, .user,.hero,.filters,.wz-steps,.wz-cover,.wz-gallery,.tileactions,header')].filter(el=>el.clientWidth>0&&el.scrollWidth>el.clientWidth+4).map(el=>el.className+':'+el.scrollWidth+'/'+el.clientWidth));
   if(bad.length){console.log('Layout',label,bad);errors.push(label)}
 };

 await click('[data-act=themeShelf]');
 await page.waitForSelector('.th-tile');
 await page.waitForTimeout(300);
 assert.ok(await page.locator('.th-tile').count()>=45);
 await snap('shelf');await check('shelf');
 await click('[data-th=filter][data-recipe=hub]');
 assert.equal(await page.locator('.th-tile').count(),11);
 await page.waitForTimeout(300);await snap('hubs');
 await page.locator('#th-query').fill('станция');
 assert.equal(await page.locator('.th-tile').count(),1);
 await page.locator('#th-query').fill('');
 await click('[data-th=filter][data-recipe=game]');
 assert.equal(await page.locator('.th-tile').count(),12);
 await click('[data-th=choose][data-recipe=game-bed]');
 await snap('detail');
 await click('[data-act=close]');
 await click('[data-th=save]');
 await page.locator('#th-title').fill('QA '+Date.now());
 await click('[data-act=agree]');
 await page.waitForSelector('[data-th=filter][data-recipe=own][aria-pressed=true]');
 const id=await page.locator('[data-th=remove]').last().getAttribute('data-recipe');
 await click('[data-th=remove][data-recipe="'+id+'"]');
 await click('[data-act=agree]');
 await page.waitForSelector('[data-th=remove][data-recipe="'+id+'"]',{state:'detached'});
 await click('[data-th=filter][data-recipe=game]');
 for(const width of [1050,760,375]){
   await page.setViewportSize({width,height:800});
   await check('gallery'+width);
   if(width===375)await snap('mobile');
 }
 await click('[data-th=choose][data-recipe=game-bed]');
 await click('[data-act=agree]');
 await page.waitForSelector('[name=version]');
 assert.equal(await page.inputValue('[name=version]'),'1.21.1');
 assert.equal(await page.inputValue('[name=name]'),'BedWars');
 await click('[data-wz=folder]');await click('[data-wz=next]');
 await page.waitForSelector('[name=game]');
 assert.equal(await page.inputValue('[name=game]'),'adventure');
 assert.equal(await page.inputValue('[name=world]'),'flat');
 assert.equal(await page.isDisabled('[name=game]'),true);
 console.log('45 recipes, categories, search, preview, own save/remove, BedWars preset, responsive layouts passed');
 if(errors.length)throw Error('Failures: '+errors.join(', '));
})().catch(err=>{console.error(err.message,err.stack?.slice(0,320));process.exitCode=1}).finally(async()=>{ps.stdin.end();if(browser)await browser.close()});
