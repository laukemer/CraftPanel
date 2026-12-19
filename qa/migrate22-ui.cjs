// Pass the isolated folder printed by migrate22.ps1. This test never applies a change.
const path=require('node:path'),fs=require('node:fs'),assert=require('node:assert/strict');
const {spawn}=require('node:child_process'),{createInterface}=require('node:readline');
const dir=path.resolve(__dirname,'../panel'),base=path.resolve(process.argv[2]||'');
if(path.dirname(base)!==__dirname||!/^migrate22-[a-f0-9]{8}$/.test(path.basename(base)))throw Error('Use an isolated QA folder');
const {chromium}=require(process.env.PLAYWRIGHT_DIR||'playwright');
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./Bridge.ps1'],{cwd:dir,windowsHide:true,env:{...process.env,PSModulePath:path.join(process.env.SystemRoot,'System32/WindowsPowerShell/v1.0/Modules'),LOCALAPPDATA:base}});
const q=[];ps.stderr.on('data',d=>console.log('PS',d.toString().slice(0,200)));
createInterface({input:ps.stdout}).on('line',l=>q.shift()(JSON.parse(l)));
function invoke(data){return new Promise(done=>{q.push(done);ps.stdin.write(JSON.stringify(data)+'\n')})}
let browser;
(async()=>{
 browser=await chromium.launch({executablePath:process.env.CHROME_PATH||'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--disable-background-networking']});
 const page=await browser.newPage({viewport:{width:1440,height:890}});
 page.setDefaultTimeout(45000);
 const errors=[];
 page.on('pageerror',e=>{errors.push(e.message);console.log('PAGE ERROR',e.message,e.stack?.slice(0,330))});
 await page.route('**/*',route=>{
   const url=new URL(route.request().url()),file=path.basename(url.pathname);
   if(url.host!=='panel.example'||!/^[a-z.]+$/.test(file))return route.abort();
   if(!fs.existsSync(path.join(dir,'ui',file)))return route.abort();
   return route.fulfill({path:path.join(dir,'ui',file)});
 });
 await page.exposeFunction('bridgeCall',async data=>{
   if(data.op==='appUpdate')return {ok:false,error:'Native updater is tested separately'};
   if(!['migrateCheck','packMeta','contentList','contentCheck','wizardMeta','library','catalog','state','schema','log','wizardBuilds','migrateInfo','migrateCheck','migratePlan'].includes(data.op))return {ok:false,error:'Read-only UI QA'};
   const answer=await invoke(data);
   if(!answer.ok)console.log('Bridge',data.op,answer.error?.slice(0,190));
   return answer;
 });
 await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
 await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
 const click=async selector=>page.locator(selector).first().click();
 await click('.libraryCard [data-act="selectServer"]');
 await click('[data-page="settings"]');
 await click('[data-page="migrate"]');
 await page.waitForSelector('[data-mg="build"]:enabled');
 await click('[data-change="check"]');
 await page.waitForSelector('[data-change="update"]');
 assert.equal(await page.locator('[data-mg="version"]').inputValue(),'1.21.1');
 for(const width of [1440,1024,768,375,1920]){
   await page.setViewportSize({width,height:890});
   const overflow=await page.evaluate(()=>[...document.querySelectorAll('.mg-body, .mg-body .body, #content, #page')].filter(e=>e.scrollWidth>e.clientWidth+1).map(e=>e.className));
   assert.deepEqual(overflow,[]);
   if([1440,375].includes(width))await page.screenshot({path:path.join(__dirname,'migrate22-'+width+'.png'),animations:'disabled'});
 }
 await page.selectOption('[data-mg="version"]','1.21.2');
 await click('[data-change="plan"]');
 await page.waitForSelector('#dialog[open]');
 assert.match(await page.locator('#dialog').innerText(),/1\.21\.2/);
 await page.keyboard.press('Escape');
 await page.selectOption('[data-mg="core"]','Fabric');
 await page.waitForSelector('[data-mg="build"]:enabled');
 assert.equal(await page.locator('[data-mg="core"]').inputValue(),'Fabric');
 await page.selectOption('[data-mg="core"]','Paper');
 await page.waitForSelector('[data-mg=contact]:visible');
 await page.keyboard.press('Escape');
 await page.waitForSelector('#page.settings');
 assert.deepEqual(errors,[]);
 console.log('5 layouts, updates, target selection, compatibility prompt, loader, PaperMC contact, Escape passed');
})().catch(error=>{console.error(error);process.exitCode=1}).finally(async()=>{ps.stdin.end();await browser?.close()});
