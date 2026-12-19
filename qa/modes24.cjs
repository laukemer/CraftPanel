// Optional argument: directory containing the official 26.4 server.jar and an
// already accepted eula.txt. The test only reads those two files and runs a copy.
const path=require('node:path'),fs=require('node:fs'),assert=require('node:assert/strict');
const {spawn}=require('node:child_process'),{createInterface}=require('node:readline'),{createHash,randomUUID}=require('node:crypto');
const {chromium}=require(process.env.PLAYWRIGHT_DIR||'playwright');
const root=fs.mkdtempSync(path.join(__dirname,'modes24-')),panel=path.resolve(__dirname,'../panel');
const local=path.join(root,'user'),dir=path.join(root,'test'),registry=path.join(local,'CraftPanel','servers'),engine=path.join(dir,'.craftpanel','engine.json');
const live=!!process.argv[2],id=randomUUID().replaceAll('-',''),rec=path.join(registry,id+'.json');
const write=(file,data)=>fs.writeFileSync(file,JSON.stringify(data));
const read=file=>JSON.parse(fs.readFileSync(file,'utf8'));
fs.mkdirSync(registry,{recursive:true});
fs.mkdirSync(path.dirname(engine),{recursive:true});
if(live){
  const jar=path.resolve(process.argv[2],'server.jar'),eula=path.resolve(process.argv[2],'eula.txt');
  assert.match(fs.readFileSync(eula,'utf8'),/^eula=true\s*$/m);
  assert.equal(createHash('sha256').update(fs.readFileSync(jar)).digest('hex'),'1b7108022d738aa558ae4834cc361f9fc0082f63b9d4962f21b191866e62465d');
  fs.copyFileSync(jar,path.join(dir,'server.jar'));
  fs.copyFileSync(eula,path.join(dir,'eula.txt'));
}
const ps=spawn(process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoProfile','-NonInteractive','-File','./Bridge.ps1'],{cwd:panel,windowsHide:true,env:{...process.env,PSModulePath:path.join(process.env.SystemRoot,'System32/WindowsPowerShell/v1.0/Modules'),LOCALAPPDATA:local}});
const q=[];ps.stderr.on('data',d=>console.log(d.toString().slice(0,250)));
createInterface({input:ps.stdout}).on('line',line=>q.shift()(JSON.parse(line)));
function invoke(data){return new Promise(done=>{q.push(done);ps.stdin.write(JSON.stringify({...data,sid:id})+'\n')})}
async function request(op,data={}){
  const r=await invoke({op,...data});
  if(!r.ok)throw Error(r.error);
  return r.data;
}
let browser;
(async()=>{
  console.log('Isolated QA',root);
  const props=path.join(dir,'server.properties'),port=39373;
  const base='server-ip=127.0.0.1\nserver-port='+port+'\nonline-mode=true\nlevel-seed=42\nview-distance=32\nsimulation-distance=6\nmax-players=1\nlevel-name=world\n';
  fs.writeFileSync(props,base);
  const old={id,path:dir,port,name:'Modes QA',core:'Vanilla',version:'1.12.2',major:8,legacy:false,heap:2,java:'',jar:'server.jar',argFile:''};
  const src={...old,version:'26.4',major:25};
  const preview=profile=>request('modeInfo',{profile});
  const apply=(info,name,values={},extra={})=>request('modeSave',{name,values,profile:info.profile,confirm:'MODE',proof:info.proof,backup:false,...extra});
  write(rec,{...src,core:'Velocity'});
  await assert.rejects(preview('MANAGED'),/совместимых/);
  write(rec,old);
  const a=await preview('MANAGED');
  assert(!a.fields.Sim&&!a.fields.Entity&&!a.fields.Cpu);
  assert.deepEqual(a.fields.Gc,['default','g1']);
  const schema=await request('schema');
  assert(schema['spawn-animals']&&schema['spawn-npcs']&&schema['spawn-monsters']);
  await assert.rejects(apply(a,'custom',{...a.current,Sim:2}),/Неподдерживаемый/);
  write(rec,{...old,version:'1.2.5'});
  const historic=await request('schema');
  assert.deepEqual(historic.gamemode.slice(2),['0','1']);
  assert.deepEqual(historic['level-type'].slice(2),['default','flat']);
  assert(!historic['force-gamemode']&&!historic['spawn-protection']&&!historic['enable-command-block']);
  const logs=path.join(dir,'logs'),classic=path.join(dir,'server.log');
  fs.mkdirSync(logs,{recursive:true});
  fs.writeFileSync(classic,'[INFO] Done (2ns)!\n');
  fs.utimesSync(classic,1,1);
  fs.writeFileSync(path.join(logs,'java-stderr.log'),'[INFO] Current message\n');
  assert.equal((await request('state')).logFile,'java-stderr.log');
  assert.deepEqual((await request('state')).log,['[INFO] Current message']);
  assert.deepEqual((await request('log',{name:'server.log'})).lines,['[INFO] Done (2ns)!']);
  fs.utimesSync(path.join(logs,'java-stderr.log'),2,2);
  fs.appendFileSync(classic,'[INFO] Ready\n');
  assert.equal((await request('state')).logFile,'server.log');
  assert.equal((await request('state')).log.at(-1),'[INFO] Ready');
  assert.equal((await request('state')).count,0);
  await apply(await preview('MANAGED'),'quality');
  assert.equal((await request('state')).props['simulation-distance'],undefined);
  assert(!fs.readFileSync(props,'utf8').includes('entity-broadcast-range-percentage'));
  fs.writeFileSync(props,base);
  write(rec,{...src,legacy:true,core:'Fabric'});
  const legacy=await preview('PERFORMANCE');
  assert.equal(legacy.current.View,32);assert.equal(legacy.current.Sim,6);
  assert.equal(legacy.presets.performance.Lod,32);
  assert.equal(fs.readFileSync(props,'utf8'),base);
  assert.equal(read(rec).tuning,undefined);
  await apply(legacy,'quality');
  const tuned=await preview('TUNED');
  assert.equal(tuned.current.Threads,3);
  assert.equal(tuned.current.Ratio,'0.70');
  await assert.rejects(apply(tuned,'custom',{...tuned.current,Ratio:'1.05'}),/Ratio/);
  await assert.rejects(apply(tuned,'custom',{...tuned.current,Total:12,Speed:55}),/скорость/);
  assert.equal((await preview('PERFORMANCE')).current.View,32);
  assert.equal(fs.readFileSync(props,'utf8'),base);
  assert(!fs.existsSync(path.join(dir,'config','panel-profiles.json')));
  write(rec,src);
  write(engine,{core:'Vanilla',game:'26.4',major:25,heap:2,minHeap:1,cpu:2});
  await assert.rejects(request('log',{name:'server.log'}),/Журнал не найден/);
  const info=await preview('MANAGED');
  assert.equal(Object.keys(info.presets).length,5);
  assert.equal(info.current.Heap,2);
  assert(!(await request('schema'))['spawn-monsters']);
  await assert.rejects(apply(info,'unknown'),/режим/);
  await assert.rejects(apply(info,'performance',{},{confirm:'No'}),/Подтвердите/);
  for(const Flags of ['-XX:+UseZGC','-Xmx9G','@unsafe','-jar example.jar','-XX:+AlwaysPreTouch\n','-XX:+DisableExplicitGC -XX:+DisableExplicitGC','-XX:MaxGCPauseMillis=50000']){
    await assert.rejects(apply(info,'custom',{...info.current,Flags}),/JVM/);
  }
  await assert.rejects(apply(info,'custom',{...info.current,Min:3}),/Стартовая/);
  await assert.rejects(apply(info,'custom',{...info.current,View:2}),/View/);
  await assert.rejects(apply(info,'custom',{...info.current,View:3,Sim:5}),/Симуляция/);
  await apply(info,'balanced',{Heap:999},{backup:true});
  assert.equal(read(rec).tuning.values.View,info.presets.balanced.View);
  assert.equal(read(engine).heap,2);
  assert(fs.readdirSync(path.join(dir,'backups')).some(s=>s.endsWith('.zip')));
  await assert.rejects(apply(info,'vanilla'),/изменились/);
  assert.equal((await request('state')).props['view-distance'],String(info.presets.balanced.View));
  const runtime=await request('serverConfig',{section:'runtime'});
  const choice=runtime.runtimes.find(x=>x.major===25&&x.installed);
  if(choice)await request('serverRuntime',{proof:runtime.proof,confirm:'RUNTIME',runtime:choice.id,heap:2});
  if(live)assert(choice,'Live QA needs Java 25 already installed');
  console.log('Modes API passed');
  browser=await chromium.launch({executablePath:process.env.CHROME_PATH||'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--disable-background-networking']});
  const page=await browser.newPage({viewport:{width:1440,height:890}});
  page.setDefaultTimeout(30000);
  const errors=[];
  page.on('pageerror',e=>{errors.push(e.message);console.error(e.message)});
  await page.route('**/*',route=>{
    const url=new URL(route.request().url()),file=path.basename(url.pathname);
    if(url.host!=='panel.example'||!/^[a-z0-9.-]+$/.test(file))return route.abort();
    if(!fs.existsSync(path.join(panel,'ui',file)))return route.abort();
    return route.fulfill({path:path.join(panel,'ui',file)});
  });
  await page.exposeFunction('bridgeCall',data=>['modeInfo','modeSave','serverConfig','serverRuntime','serverRules','library','catalog','state','schema','log'].includes(data.op)?invoke(data):{ok:false,error:'Disabled in isolated test'});
  await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
  await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
  const click=async selector=>page.locator(selector).first().click();
  async function checkLayout(group){
    for(const width of [1440,1024,768,375,1920]){
      await page.setViewportSize({width,height:890});
      const overflow=await page.evaluate(()=>[...document.querySelectorAll('.cp-mode-picker, .cp-mode-card, .cp-mode-current, .cp-mode-diff, .cp-mode-form, #content, #page, .tabs')].filter(e=>e.scrollWidth>e.clientWidth+1).map(e=>e.className));
      assert.deepEqual(overflow,[]);
      if([1440,375].includes(width))await page.screenshot({path:path.join(root,group+'-'+width+'.png'),animations:'disabled'});
    }
  }
  await click('.libraryCard [data-act="selectServer"]');
  await click('[data-act=performance]');
  await page.waitForSelector('[data-preset=quality]');
  await checkLayout('picker');
  await click('[data-preset=quality]');
  assert.equal(await page.locator('[data-preset=quality]').getAttribute('aria-pressed'),'true');
  await click('[data-preset=custom]');
  await page.fill('input[name=View]','5');
  await page.fill('input[name=Sim]','4');
  await page.selectOption('select[name=Gc]','g1');
  await page.fill('input[name=Flags]','-XX:+DisableExplicitGC -XX:+ParallelRefProcEnabled -XX:+UseStringDeduplication -XX:MaxGCPauseMillis=100');
  await checkLayout('custom');
  await click('#editor button.primary');
  await click('#dialog [data-act="agree"]');
  await page.waitForSelector('#toast:not([hidden])');
  assert.equal(read(rec).tuning.name,'custom');
  assert.equal(read(engine).gc,'g1');
  assert.equal(read(rec).tuning.values.View,5);
  assert.match(fs.readFileSync(props,'utf8'),/^view-distance=5\s*$/m);
  await page.waitForSelector('[data-preset=custom][aria-pressed=true]');
  await click('[data-name="Мобы"]');
  await page.waitForSelector('.sc-section .note');
  if(live){
    await request('start');
    const s=await request('state');
    await assert.rejects(apply(info,'vanilla'),/работает|занят/);
    const mobs={section:'mobs',session:s.session};
    const values=await request('serverConfig',mobs);
    assert.equal(values.values.grief,'true');
    assert.equal(Object.keys(values.values).length,5);
    await click('#refreshIcon');
    await page.waitForSelector('[data-live=grief]');
    await click('[data-live=grief]');
    await click('#dialog [data-act=agree]');
    await page.waitForSelector('.sc-rule:has([data-live=grief]) .pill:not(.on)');
    assert.equal((await request('serverConfig',mobs)).values.grief,'false');
    assert.deepEqual((await request('serverConfig',{...mobs,section:'rules'})).values,{pvp:'true',commands:'true'});
    assert.equal(s.count,0);
    const reported=fs.readFileSync(props,'utf8');
    assert.match(reported,/^enable-status=true$/m);
    fs.writeFileSync(props,reported.replace(/^enable-status=true$/m,'enable-status=false'));
    const withoutStatus=await request('state');
    assert.equal(withoutStatus.count,null);
    assert.equal(withoutStatus.running,true);
    await click('[data-page=home]');
    await click('#refreshIcon');
    await page.waitForSelector('#metrics .metric:first-child:has-text("Неизвестно")');
    for(const w of [375,768,1024,1440,1920]){
      await page.setViewportSize({width:w,height:890});
      assert(await page.locator('#metrics .metric').first().evaluate(e=>e.scrollWidth<=e.clientWidth+1));
    }
    await click('[data-act=restart]');
    assert.match(await page.locator('#dialog').innerText(),/Игроков в сети — неизвестно/);
    await click('#dialog [data-act=close]');
    await click('[data-page=players]');
    assert.match(await page.locator('#playerInfo').innerText(),/Онлайн неизвестен/);
    console.log('Live modes, classic logs, unavailable player status and mob rules passed');
  }
  assert.deepEqual(errors,[]);
  console.log('UI passed');
})().catch(error=>{console.error(error);process.exitCode=1}).finally(async()=>{
  try{
    if(browser)await browser.close();
    if(live&&fs.existsSync(rec)){
      const s=await request('state');
      if(s.running)await request('stop',{confirm:s.session});
    }
  }finally{ps.stdin.end()}
});
