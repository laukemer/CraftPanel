'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {spawn}=require('node:child_process');
const {chromium}=require(process.env.USERPROFILE+'/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
const blank=fs.mkdtempSync(path.join(__dirname,'crossplay-ui-')),folder=path.join(__dirname,'../panel');
const data=path.join(blank,'CraftPanel/servers');
fs.mkdirSync(data,{recursive:true});
for(const version of ['26.3','26.4']){
  const id=require('node:crypto').randomBytes(16).toString('hex');
  const root=path.join(blank,version);fs.mkdirSync(root);
  fs.writeFileSync(path.join(root,'server.properties'),'online-mode=true\nserver-port=35911\nserver-ip=127.0.0.1\nmax-players=10\n');
  fs.writeFileSync(path.join(data,id+'.json'),JSON.stringify({
    id,name:'Test '+version,path:root,version,jar:'fabric-server-launch.jar',core:'Fabric',legacy:false,heap:2,port:35911,java:'',major:25
  }));
}
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./Bridge.ps1'],{cwd:folder,windowsHide:true,env:{...process.env,LOCALAPPDATA:blank}});
const queue=[];
require('node:readline').createInterface({input:ps.stdout}).on('line',l=>queue.shift()(JSON.parse(l)));
let browser;
(async()=>{
  browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--disable-background-networking']});
  const page=await browser.newPage({viewport:{width:1366,height:840}}),errors=[];
  page.on('pageerror',e=>errors.push(e.message));
  await page.route('**/*',route=>{
    const url=new URL(route.request().url()),file=path.basename(url.pathname);
    if(url.hostname!=='panel.example'||!/^[a-z.]+$/.test(file))return route.abort();
    return route.fulfill({path:path.join(folder,'ui',file)});
  });
  await page.exposeFunction('bridgeCall',input=>{
    if(!['library','catalog','state','schema','netStatus','crossplayCheck'].includes(input.op))throw Error(input.op);
    return new Promise(resolve=>{queue.push(resolve);ps.stdin.write(JSON.stringify(input)+'\n')});
  });
  await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
  await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
  for(const version of ['26.3','26.4']){
    await page.locator('.libraryCard:has-text("Test '+version+'") [data-act=selectServer]').first().click();
    await page.waitForSelector('#title');
    await page.evaluate(()=>go('network'));
    await page.locator('[data-crossplay="check"]').click();
    await page.waitForSelector('[data-crossplay-result] :is(button,.note)');
    const content=await page.innerText('[data-crossplay-result]');
    if(version==='26.3'){
      assert.ok(content.includes('Geyser')&&content.includes('Floodgate')&&content.includes('Fabric API'),content);
      for(const width of [1366,375]){
        await page.setViewportSize({width,height:840});
        const card=page.locator('article:has([data-crossplay-result])');
        await card.scrollIntoViewIfNeeded();
        await card.screenshot({path:path.join(blank,'crossplay-'+width+'.png')});
        assert.ok(await card.evaluate(el=>el.scrollWidth<=el.clientWidth+1));
      }
      await page.locator('#bedrockInstall').click();
      assert.ok((await page.innerText('#dialog')).includes('TCP и UDP'));
      await page.keyboard.press('Escape');
      await page.setViewportSize({width:1366,height:840});
      await page.evaluate(()=>go('library'));
    }else if(!content.includes('совместимость')) {
      assert.ok(content.includes('Geyser')&&content.includes('Fabric API'),content);
    }
    console.log('Checked Fabric',version);
  }
  assert.deepEqual(errors,[]);
  console.log('Crossplay UI OK',blank);
})().catch(err=>{console.error(err);process.exitCode=1}).finally(async()=>{ps.stdin.end();if(browser)await browser.close()});
