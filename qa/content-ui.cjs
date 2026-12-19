const root=require('path').resolve(__dirname,'..'),path=require('path'),fs=require('fs');
const {chromium}=require(process.env.USERPROFILE+'/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
const {spawn}=require('child_process');
const readline=require('readline');
const dir=path.join(root,'panel/ui');
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./content-ui.ps1'],{cwd:__dirname,windowsHide:true});
const replies=[];
readline.createInterface({input:ps.stdout}).on('line',l=>{try{replies.shift()(JSON.parse(l))}catch(e){console.error(l.slice(0,100))}});
ps.stderr.on('data',d=>console.log('PS',d.toString()));
function invoke(data){return new Promise(done=>{replies.push(done);ps.stdin.write(JSON.stringify(data)+'\n')})}
let browser;
(async()=>{
 browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--disable-background-networking']});
 const page=await browser.newPage({viewport:{width:1440,height:890}});
 page.setDefaultTimeout(15500);
 let errors=[];
 page.on('pageerror',e=>{errors.push(e.message);console.log('ERROR',e.message,e.stack?.slice(0,280))});
 await page.route('https://panel.example/**',route=>{
   const url=new URL(route.request().url()),file=path.basename(url.pathname);
   if(file==='app.js')return route.fulfill({contentType:'text/javascript',body:fs.readFileSync(path.join(dir,file),'utf8').split("window.addEventListener('DOMContentLoaded'")[0]});
   if(!['content.js','content.css','icon.png','icons.js','index.html','main.css','desktop.css'].includes(file))return route.fulfill({contentType:file.endsWith('css')?'text/css':'text/javascript',body:''});
   return route.fulfill({path:path.join(dir,file)});
 });
 await page.exposeFunction('bridgeCall',async data=>{
   if(!data.op.startsWith('content'))throw Error('Unexpected request '+data.op);
   const answer=await invoke(data);
   console.log(data.op,answer.ok,answer.error||'');
   return answer;
 });
 await page.addInitScript(()=>{
   let cb;
   window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})};
 });
 await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
 await page.evaluate(()=>{window.activeId='qa';st={core:'Fabric',version:'26.4',running:false,busy:false};page='content';document.querySelector('h1').textContent='Каталог';renderContent(document.querySelector('#page'))});
 const snap=async name=>page.screenshot({path:path.join(__dirname,'content-'+name+'.png'),animations:'disabled'});
 await page.waitForSelector('.ct-tile');
 await page.waitForTimeout(800);
 for(const width of [1440,1024,768,375,1920]){
   await page.setViewportSize({width,height:890});
   const bad=await page.evaluate(()=>[...document.querySelectorAll('main,.ct-shell,.ct-entry,.ct-filters,.ct-grid,.ct-tools,.ct-top,.ct-tile')].filter(el=>el.clientWidth>0&&el.scrollWidth>el.clientWidth+3).map(el=>el.className+':'+el.scrollWidth+'/'+el.clientWidth));
   if(bad.length){console.log(width,bad);errors.push('overflow '+width)}
   if([1440,375].includes(width))await snap(width);
 }
 await page.evaluate(()=>document.documentElement.dataset.theme='light');await snap('light');
 await page.evaluate(()=>{window.language='en';document.documentElement.lang='en';document.documentElement.dataset.theme='dark'});
 await page.setViewportSize({width:1024,height:740});
 await page.fill('#ct-query','lithium');
 await page.press('#ct-query','Enter');
 await page.locator('.ct-tile').first().click();
 await page.waitForSelector('#ct-release');
 await snap('detail');
 await page.click('[data-cmd=install]');
 await page.waitForSelector('.ct-entry');
 await snap('lib');
 await page.click('[data-cmd=off]');
 await page.waitForSelector('[data-cmd=on]');
 await page.click('[data-cmd=undo]');
 await page.click('[data-act=agree]');
 await page.waitForSelector('[data-cmd=off]');
 if(errors.length)throw Error('Failures: '+errors.join(', '));
 console.log('5 layouts, UI install, disable, rollback OK');
})().catch(err=>{console.error(err.message,err.stack?.slice(0,320));process.exitCode=1}).finally(async()=>{ps.stdin.end();if(browser)await browser.close()});
