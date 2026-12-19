// Isolated UI and Bridge. Only metadata and read-only operations are permitted.
const path=require('node:path'),fs=require('node:fs'),assert=require('node:assert/strict');
const {spawn}=require('node:child_process'),{createInterface}=require('node:readline'),{randomUUID}=require('node:crypto');
const {chromium}=require(process.env.PLAYWRIGHT_DIR||'playwright');
const root=fs.mkdtempSync(path.join(__dirname,'versions24-ui-')),panel=path.resolve(__dirname,'../panel');
const local=path.join(root,'user'),dir=path.join(root,'server'),registry=path.join(local,'CraftPanel','servers');
fs.mkdirSync(registry,{recursive:true});
fs.mkdirSync(path.join(dir,'.craftpanel'),{recursive:true});
const id=randomUUID().replaceAll('-','');
fs.writeFileSync(path.join(registry,id+'.json'),JSON.stringify({
  id,path:dir,port:45932,name:'History QA',core:'Vanilla',version:'1.21.8',major:21,legacy:false,heap:2,java:'',jar:'server.jar',argFile:''
}));
fs.writeFileSync(path.join(dir,'server.properties'),'server-ip=127.0.0.1\nserver-port=45932\nonline-mode=true\n');
fs.writeFileSync(path.join(dir,'eula.txt'),'eula=true\n');
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./Bridge.ps1'],{cwd:panel,windowsHide:true,env:{...process.env,PSModulePath:path.join(process.env.SystemRoot,'System32/WindowsPowerShell/v1.0/Modules'),LOCALAPPDATA:local}});
const queue=[];
ps.stderr.on('data',d=>console.log(d.toString().slice(0,250)));
createInterface({input:ps.stdout}).on('line',line=>queue.shift()(JSON.parse(line)));
function invoke(data){return new Promise(done=>{queue.push(done);ps.stdin.write(JSON.stringify(data)+'\n')})}
let browser,page;
(async()=>{
  console.log('Isolated QA',root);
  browser=await chromium.launch({executablePath:process.env.CHROME_PATH||'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--disable-background-networking']});
  page=await browser.newPage({viewport:{width:1440,height:890}});
  page.setDefaultTimeout(45000);
  const errors=[];
  page.on('pageerror',e=>{errors.push(e.message);console.error(e.message)});
  await page.route('**/*',route=>{
    const url=new URL(route.request().url()),file=path.basename(url.pathname);
    if(url.host!=='panel.example'||!/^[a-z0-9.-]+$/.test(file))return route.abort();
    if(!fs.existsSync(path.join(panel,'ui',file)))return route.abort();
    return route.fulfill({path:path.join(panel,'ui',file)});
  });
  const allowed=['library','catalog','state','schema','log','serverConfig','wizardMeta','wizardBuilds','wizardCheck','migrateInfo'];
  await page.exposeFunction('bridgeCall',async data=>{
    if(!allowed.includes(data.op))return {ok:false,error:'Disabled in isolated test'};
    const reply=await invoke(data);
    if(!reply.ok)console.log(data.op,data.core||'',reply.error);
    return reply;
  });
  await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
  const home=()=>page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
  const click=selector=>page.locator(selector).first().click();
  const search=(s)=>page.locator('.vh-filter input').fill(s);
  const choose=(s)=>click('[data-vh-id="'+s+'"]');
  async function checkLayout(group){
    for(const width of [1440,1024,768,375,1920]){
      await page.setViewportSize({width,height:890});
      const overflow=await page.evaluate(()=>[...document.querySelectorAll('.vh,.vh-content,.vh-list,.vh-info,.vh-filter,.vh-choices,#content,#page')].filter(e=>e.scrollWidth>e.clientWidth+1).map(e=>[e.className,e.scrollWidth,e.clientWidth]));
      assert.deepEqual(overflow,[]);
      if([1440,375].includes(width))await page.locator('.vh').screenshot({path:path.join(root,group+'-'+width+'.png'),animations:'disabled'});
    }
  }
  await home();
  await click('[data-act=createServer]');
  await click('[data-name=clean]');
  await click('.vh>summary');
  await page.waitForSelector('.vh-row small');
  assert(await page.locator('.vh-row').count()>800);
  await checkLayout('full');
  await page.setViewportSize({width:1440,height:890});
  await page.locator('.vh-filter select').selectOption('Alpha');
  await search('a1.2.6');await choose('a1.2.6');
  await page.waitForSelector('.vh-check .note');
  assert.equal(await page.locator('[data-vh-core]').count(),0);
  await checkLayout('alpha');
  await page.locator('.vh-filter select').selectOption('Snapshot');
  await search('20w45a');await choose('20w45a');
  await page.waitForSelector('[data-vh-core=Vanilla]');
  assert.match(await page.locator('[data-vh-core=Vanilla]').innerText(),/Java 8/);
  await checkLayout('snapshot');
  await click('[data-vh-core=Vanilla]');
  await page.waitForFunction(()=>document.querySelector('[name=pickedBuild]')?.value==='20w45a');
  assert(await page.locator('#egExperimental').isChecked());
  await home();
  await click('.libraryCard [data-act="selectServer"]');
  await click('[data-page="settings"]');
  await click('[data-page="migrate"]');
  await page.waitForSelector('[data-mg=build]:enabled');
  await click('.vh>summary');
  await page.waitForSelector('.vh-row small');
  await search('26.4.1-rc-4');await choose('26.4.1-rc-4');
  await page.waitForSelector('.vh-check .note');
  assert.equal(await page.locator('[data-vh-core]').count(),0);
  await search('1.7.10');await choose('1.7.10');
  await page.waitForSelector('[data-vh-core=Vanilla]');
  await checkLayout('migration');
  await click('[data-vh-core=Vanilla]');
  await page.waitForFunction(()=>document.querySelector('[data-mg=build]')?.value==='1.7.10');
  assert.deepEqual(errors,[]);
  console.log('PASS history, 3 filters, server warning, Java, preview guard, wizard + migration, 5 widths');
})().catch(async e=>{
  console.error(e);
  if(page)console.log((await page.locator('#page').innerText()).slice(-800));
  process.exitCode=1;
}).finally(async()=>{if(browser)await browser.close();ps.stdin.end()});
