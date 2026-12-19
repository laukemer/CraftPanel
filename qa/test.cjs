const root=require('path').resolve(__dirname,'..'),path=require('path'),fs=require('fs');
const {chromium}=require(process.env.USERPROFILE+'/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
const {spawn}=require('child_process');
const readline=require('readline');
const dir=path.join(root,'test/tools/panel');
if(!dir.endsWith('test\\tools\\panel')||fs.existsSync(path.join(root,'test/state/session.json')))throw Error('Incorrect fixture');
fs.writeFileSync(path.join(root,'test/usercache.json'),JSON.stringify(['Frost','wander0','GentleMan'].map(name=>({name,uuid:require('crypto').randomUUID(),expiresOn:'2027-01-30 00:00:00 +0000'}))));
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./Bridge.ps1'],{cwd:dir,windowsHide:true});
const replies=[];
readline.createInterface({input:ps.stdout}).on('line',l=>{try{replies.shift()(JSON.parse(l))}catch(e){console.error(l.slice(0,100))}});
ps.stderr.on('data',d=>console.log('PS',d.toString()));
function invoke(data){return new Promise(done=>{replies.push(done);ps.stdin.write(JSON.stringify(data)+'\n')})}
let browser;
(async()=>{
 browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--disable-background-networking']});
 const page=await browser.newPage({viewport:{width:1420,height:885}});
 page.setDefaultTimeout(6000);
 const errors=[];
 page.on('pageerror',e=>{errors.push(e.message);console.log('PAGE ERROR',e.message,e.stack?.slice(0,380))});
 page.on('console',m=>{if(m.type()==='error')console.log(m.text().slice(0,290))});
 await page.route('**/*',route=>{
   const url=new URL(route.request().url()),file=path.basename(url.pathname);
   if(url.host!=='panel.example'||!/^[a-z.]+$/.test(file))return route.abort();
   return route.fulfill({path:path.join(root,'panel/ui',file)});
 });
 await page.exposeFunction('bridgeCall',async data=>{
   if(!['state','schema','catalog','log','plan','settings','profile','verify'].includes(data.op))throw Error('Unexpected request '+data.op);
   const answer=await invoke(data);
   if(!answer.ok)console.log('Bridge',data.op,answer.error);
   return answer;
 });
 await page.addInitScript(()=>{
   let cb;
   window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})};
 });
 await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
 const snap=async name=>page.screenshot({path:path.join(__dirname,name+'.png'),animations:'disabled'});
 await page.waitForSelector('#title',{timeout:15000}).catch(async e=>{console.log((await page.locator('body').innerText()).slice(-400));throw e});
 await page.waitForTimeout(100);
 await page.evaluate(()=>{const el=document.querySelector('#title');el.textContent='Private world';});
 await snap('home');
 const go=async k=>page.evaluate(p=>go(p),k);
 const click=async a=>page.locator('[data-act="'+a+'"]').first().click();
 const expect=(cond,msg)=>{if(!cond)throw Error(msg)};
 const count=async sel=>page.locator(sel).count();
 const widths=[1440,1024,768,375,1920];
 let screens=0;
 for(const width of widths){
   await page.setViewportSize({width,height:width===375?812:width===1024?700:900});
   for(const name of ['home','settings','console','players','logs','copies','mods','world','network']){
     await go(name);await page.waitForTimeout(35);
     const bad=await page.evaluate(()=>[...document.querySelectorAll('main, .metric, .card, .item, .cardhead, .row, .fields,.facts, .user,.hero,.filters')].filter(el=>el.clientWidth>0&&el.scrollWidth>el.clientWidth+3).map(el=>el.className+':'+el.scrollWidth+'/'+el.clientWidth));
     if(bad.length){console.log(width,name,bad);errors.push(name+width)}
     if((width===375&&['home','world'].includes(name))||(width===1024&&name==='home')||(width===1440&&['settings','players','copies','world','logs'].includes(name)))await snap(name+width);
     screens++;
   }
 }
 console.log('Layouts checked',screens);
 await page.setViewportSize({width:1350,height:870});
 await go('players');
 await page.fill('#playerQuery','fros');
 expect(await count('#playerList .user')===1,'Player search');
 await click('user');await page.selectOption('#action','op');
 expect((await page.innerText('#extra')).includes('Проверка аккаунтов'),'OP confirmation');
 await page.keyboard.press('Escape');
 await go('world');
 await click('plan');await page.waitForSelector('#estimate .facts');
 await click('reset');expect(await page.isDisabled('[data-act=agree]'),'Empty reset');
 await page.fill('#proof','RESET');expect(await page.isEnabled('[data-act=agree]'),'Typed reset');
 await page.keyboard.press('Escape');
 await go('copies');await page.waitForTimeout(200);await click('restore');await page.keyboard.press('Escape');
 await go('logs');await page.waitForSelector('.line');await page.fill('#filter','Done (');
 expect(await count('.line')>0,'Log search');
 await page.fill('#filter','');const files=await page.locator('#filename option').allTextContents();
 const gz=files.find(t=>t.includes('.gz'));if(gz){await page.selectOption('#filename',{label:gz});await page.waitForSelector('.line')}
 await go('settings');console.log('Fields',await count('#editor [name]'));
 const motd='Проверка '+Date.now();
 await page.fill('[name=motd]',motd);
 await page.locator('#editor .primary').click();
 await page.waitForFunction(t=>st.props.motd===t&&!task,motd,{timeout:9000});
 await page.locator('[data-name="Профили"]').click();
 expect(await count('#editor [name]')===10,'Profile keys');
 const heap=(await page.inputValue('[name=Heap]'))==='5'?6:5;
 await page.fill('[name=Heap]',String(heap));await page.locator('#editor .primary').click();
 await page.waitForFunction(n=>st.profiles.PERFORMANCE.Heap===n&&!task,heap,{timeout:9000});
 for(const group of ['Доступ','Генерация','Система','Ресурсы']){
   await page.locator('[data-name="'+group+'"]').click();
   expect(await count('#editor [name]')>0,'Empty editor '+group);
 }
 await go('home');await page.selectOption('#mode','LOCAL');
 expect((await page.innerText('.address')).includes('127.0.0.1'),'Local mode');
 console.log('Forms, profiles, logs, player search, planning, reset/restore cancel OK');
 if(errors.length)throw Error('Failures: '+errors.join(', '));
})().catch(err=>{console.error(err.message,err.stack?.slice(0,320));process.exitCode=1}).finally(async()=>{ps.stdin.end();if(browser)await browser.close()});
