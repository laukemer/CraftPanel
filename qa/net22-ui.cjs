const path=require('path'),fs=require('fs'),assert=require('node:assert/strict'),{spawn}=require('child_process');
const root=path.resolve(__dirname,'..'),dir=path.join(root,'panel'),base=path.join(__dirname,'net22-lab');
const {chromium}=require(process.env.CP_PLAYWRIGHT||'playwright');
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
   if(url.host!=='panel.example'||!/^[a-z.]+$/.test(file))return route.abort();
   if(!fs.existsSync(path.join(dir,'ui',file)))return route.abort();
   return route.fulfill({path:path.join(dir,'ui',file)});
 });
 await page.exposeFunction('bridgeCall',async data=>{
   if(data.op==='appUpdate')return {ok:false,error:'Native updater is tested separately'};
   assert.ok(['migrateCheck','packMeta','contentList','contentCheck','wizardMeta','library','state','catalog','schema','log','netStatus'].includes(data.op),'Unexpected operation '+data.op);
   const answer=await invoke(data);
   if(!answer.ok)console.log('Bridge',data.op,answer.error?.slice(0,190));
   return answer;
 });
 await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
 await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
 const snap=async name=>page.screenshot({path:path.join(__dirname,'net22-'+name+'.png'),animations:'disabled'});
 const click=async selector=>page.locator(selector).first().click();
 await page.waitForSelector('.libraryCard');
 await click('.libraryCard:has-text("Network QA") [data-act=selectServer]');
 await page.waitForFunction(()=>!!window.renderNetwork&&!!document.querySelector('[data-page=network]'));
 await click('[data-page=network]');
 await page.waitForSelector('#netCheck[data-state=stopped]');
 await click('[data-network=direct]');
 await page.fill('input[name=wan]','100.70.1.2');
 await page.focus('[data-network=reload]');
 await page.keyboard.press('Enter');
 await page.waitForSelector('[data-network=reload]:enabled');
 assert.equal(await page.inputValue('input[name=wan]'),'100.70.1.2');
 await click('[data-network=public]');
 await page.waitForSelector('dialog[open]');
 await page.keyboard.press('Escape');
 await page.waitForSelector('dialog[open]',{state:'detached'});
 let count=0;
 for(const width of [1440,1024,768,375,1920]){
   await page.setViewportSize({width,height:width===375?820:900});
   for(const method of ['playit','direct','nat','ssh','frp','external','ngrok']){
     await click('[data-network='+method+']');
     assert.equal(await page.locator('.net-plan dt').count(),6);
     if(method==='direct')await click('#netForm summary');
     const wide=await page.evaluate(()=>[...document.querySelectorAll('main, .cp-net,.cp-net .card,.cp-net .body,.net-plan,.net-plan div,.cp-net .cardhead, #netCheck,.cp-net .row,.cp-net .fields,.cp-net .facts,.cp-netmethods,.cp-netmethods button')].filter(el=>el.clientWidth>0&&el.scrollWidth>el.clientWidth+3).map(el=>el.className+':'+el.scrollWidth+'/'+el.clientWidth));
     if(wide.length)errors.push(width+' '+method+' '+wide.join(' '));
     count++;
     if(width===1440&&method==='playit'||width===375&&method==='direct'){
       await page.locator('main').evaluate(el=>el.scrollTop=0);await snap(width+'-top');
       await page.locator('#netForm').evaluate(el=>el.scrollIntoView({block:'start'}));await snap(width+'-options');
     }
   }
 }
 assert.deepEqual(errors,[]);
 console.log('PASS',count,'network layouts, keyboard, preserve input, external cancellation');
})().catch(err=>{console.error(err.message,err.stack?.slice(0,340));process.exitCode=1}).finally(async()=>{ps.stdin.end();if(browser)await browser.close()});
