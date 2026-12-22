'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {randomUUID}=require('node:crypto'),{spawn}=require('node:child_process'),{createInterface}=require('node:readline');
const {chromium}=require(process.env.PLAYWRIGHT_DIR||'playwright');
const panel=path.resolve(process.argv[2]||path.join(__dirname,'../panel')),root=fs.mkdtempSync(path.join(__dirname,'listingui-')),server=path.join(root,'sandbox');
const registry=path.join(root,'CraftPanel','servers'),id=randomUUID().replaceAll('-',''),rec=path.join(registry,id+'.json');
const record={id,path:server,name:'Listing QA',core:'Vanilla',version:'26.4',major:25,port:39564,heap:2,legacy:false,jar:'server.jar',java:'',argFile:''};
const props=path.join(server,'server.properties'),dat=path.join(server,'world','level.dat');
fs.mkdirSync(registry,{recursive:true});fs.mkdirSync(path.dirname(dat),{recursive:true});
fs.writeFileSync(dat,'fixture');fs.writeFileSync(rec,JSON.stringify(record));
fs.writeFileSync(props,'motd=old\nlevel-name=world\nlevel-seed=42\nserver-ip=127.0.0.1\nserver-port=39564\nhardcore=true\n');
const client=path.join(root,'.tlauncher/legacy/Minecraft/game'),list=path.join(client,'servers.dat');
fs.mkdirSync(client,{recursive:true});
const original=Buffer.from('0a0000090007736572766572730a000000010800046e616d65000444656d6f080002697000096c6f63616c686f73740000','hex');
fs.writeFileSync(list,original);
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./Bridge.ps1'],{cwd:panel,windowsHide:true,env:{...process.env,PSModulePath:path.join(process.env.SystemRoot,'System32/WindowsPowerShell/v1.0/Modules'),LOCALAPPDATA:root,APPDATA:root}});
const q=[];ps.stderr.on('data',d=>console.log(d.toString().slice(0,250)));
createInterface({input:ps.stdout}).on('line',line=>q.shift()(JSON.parse(line)));
function invoke(data){return new Promise(done=>{q.push(done);ps.stdin.write(JSON.stringify({...data,sid:id})+'\n')})}
let browser;
(async()=>{
 console.log('Isolated QA',root);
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
   if(!['library','catalog','state','schema','listingInfo','listingSave','localTitleInfo','localTitleSave'].includes(data.op))return {ok:false,error:'Unavailable in isolated test'};
   const result=await invoke(data);
   if(!result.ok)console.log('Bridge',data.op,result.error);
   return result;
 });
 await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
 if(process.env.LISTING_LIGHT){
   await page.emulateMedia({reducedMotion:'reduce'});
   await page.addInitScript(()=>{localStorage.setItem('craft.theme','light');localStorage.setItem('craft.lang','en')});
 }
 await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
 const click=async selector=>page.locator(selector).first().click();
 await click('.libraryCard [data-act="selectServer"]');
 await click('[data-page="settings"]');
 await click('[data-name="Список серверов"]');
 const input=page.locator('#listingMotd');
 assert.equal(await input.inputValue(),'old');
 await input.fill('a\nb\nc');
 assert.equal(await input.evaluate(el=>el.checkValidity()),false);
 const motd='§aСеверная долина\nВыживание с друзьями';
 await input.fill(motd);
 assert.equal(await page.locator('#listingPreview').innerText(),'Северная долина\nВыживание с друзьями');
 const checked=await page.evaluate(async()=>{
   const canvas=document.createElement('canvas');
   canvas.width=300;canvas.height=120;
   const ctx=canvas.getContext('2d');
   ctx.fillStyle='red';ctx.fillRect(90,0,120,120);
   const results=[];
   for(const type of ['image/png','image/jpeg','image/webp']){
     const blob=await new Promise(resolve=>canvas.toBlob(resolve,type));
     const icon=await makeListingIcon(blob);
     const img=new Image();img.src=icon;await img.decode();
     ctx.drawImage(img,0,0);
     results.push(img.width===64&&img.height===64&&ctx.getImageData(4,4,1,1).data[0]>230);
   }
   const big=new DataView(await (await new Promise(resolve=>canvas.toBlob(resolve))).arrayBuffer());
   big.setUint32(16,12000);big.setUint32(20,12000);
   try{await makeListingIcon(new Blob([big],{type:'image/png'}))}
   catch(err){results.push(err.message.includes('40'))}
   return results;
 });
 assert.deepEqual(checked,[true,true,true,true]);
 await input.focus();
 await page.keyboard.press('Tab');
 assert.equal(await page.evaluate(()=>document.activeElement.id),'listingChoose');
 await page.locator('#listingFile').setInputFiles(path.join(panel,'ui/icon.png'));
 await page.waitForSelector('#listingPicture img');
 for(const width of [1440,1024,768,375,320]){
   await page.setViewportSize({width,height:915});
   await page.evaluate(()=>document.fonts.ready);
   if([1440,375].includes(width))await page.screenshot({path:path.join(root,width+'.png')});
   assert.deepEqual(await page.evaluate(()=>[...document.querySelectorAll('#page,#content,.listing,.listing-grid,.listing-local,.listing-preview,.listing .actions')].filter(e=>e.scrollWidth>e.clientWidth+1).map(e=>[e.className,e.scrollWidth,e.clientWidth])),[]);
 }
 await page.setViewportSize({width:1152,height:860});
 await page.evaluate(()=>document.body.style.zoom='2');
 assert(await page.evaluate(()=>document.querySelector('.listing').scrollWidth<=document.querySelector('.listing').clientWidth+1));
 await page.evaluate(()=>document.body.style.zoom='1');
 await click('#listingLocal');
 await page.waitForSelector('#localEntry option[value="0"]',{state:'attached'});
 assert.equal(await page.isDisabled('#dialog [data-act="agree"]'),true);
 await page.selectOption('#localEntry','0');
 assert.equal(await page.inputValue('#localName'),'Demo');
 await page.fill('#localName','Мой мир');
 await page.screenshot({path:path.join(root,'local.png')});
 await click('#dialog [data-act="agree"]');
 await page.waitForFunction(()=>!document.querySelector('#dialog').open&&!document.querySelector('#task:not([hidden])'));
 const data=await invoke({op:'localTitleInfo',profile:'legacy'});
 assert(data.ok,data.error);
 assert.equal(data.data.entries[0].name,'Мой мир');
 assert.deepEqual(fs.readFileSync(path.join(client,fs.readdirSync(client).find(f=>f.endsWith('.bak')))),original);
 assert.equal(await input.inputValue(),motd);
 await click('[data-name="Основные"]');
 await click('#dialog [data-act="agree"]');
 await page.waitForSelector('.field [name=motd]');
 assert.equal(await page.inputValue('.field [name=motd]'),motd);
 assert.equal(await page.evaluate(()=>isDirty()),false);
 const info=await invoke({op:'listingInfo'});
 assert.equal(info.data.motd,motd);assert(info.data.hasIcon&&!info.data.invalid);
 await click('[data-name="Список серверов"]');
 await click('#listingReset');
 await click('.listing [type=submit]');
 await page.waitForFunction(()=>document.querySelector('#listingReset')?.disabled&&document.querySelector('#task').hidden);
 assert.equal((await invoke({op:'listingInfo'})).data.hasIcon,false);
 assert.equal(fs.readFileSync(dat,'utf8'),'fixture');
 assert.deepEqual(errors,[]);
 console.log('OK: listing, five widths, image upload + reset, two-line preview, local rename + backup, unsaved edits and general settings.');
})().catch(e=>{console.error(e);process.exitCode=1}).finally(async()=>{if(browser)await browser.close();ps.stdin.end()});
