// Optional argument: directory containing the official 26.4 server.jar and an
// already accepted eula.txt. The test only reads those two files and runs a copy.
const path=require('node:path'),fs=require('node:fs'),assert=require('node:assert/strict');
const {spawn}=require('node:child_process'),{createInterface}=require('node:readline'),{createHash,randomUUID}=require('node:crypto');
const {chromium}=require(process.env.PLAYWRIGHT_DIR||'playwright');
const root=fs.mkdtempSync(path.join(__dirname,'settings23-')),panel=path.resolve(__dirname,'../panel');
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
  const props=path.join(dir,'server.properties'),port=39353;
  fs.writeFileSync(props,'server-ip=127.0.0.1\nserver-port='+port+'\nonline-mode=true\nlevel-seed=42\nview-distance=4\nsimulation-distance=3\nmax-players=1\n');
  const src={id,path:dir,port,name:'Settings QA',core:'Vanilla',version:'1.21.8',major:21,legacy:false,heap:2,java:'',jar:'server.jar',argFile:''};
  write(rec,src);
  const schema=await request('schema'),state=await request('state');
  assert(schema.pvp&&schema['enable-command-block']);
  assert.equal(state.props['view-distance'],'4');
  const values={pvp:'false','enable-command-block':'true','view-distance':'6','simulation-distance':'4',difficulty:'normal','generate-structures':'true','level-type':'minecraft:normal'};
  await request('settings',{before:state.props,values});
  const savedText=fs.readFileSync(props,'utf8');
  fs.appendFileSync(props,'\n pvp=true\n');
  await assert.rejects(request('settings',{before:(await request('state')).props,values:{pvp:'true'}}),/Неоднозначная/);
  fs.writeFileSync(props,savedText);
  write(rec,{...src,version:'1.12.2',major:8});
  const old=await request('schema');
  assert.equal(old.gamemode[2],'0');assert.equal(old.difficulty[5],'3');
  assert.deepEqual(old['level-type'].slice(2),['default','flat','largeBiomes','amplified']);
  assert(!old['simulation-distance']);
  write(rec,src);
  const changed=await request('state');
  for(const [k,v] of Object.entries(values))assert.equal(changed.props[k],v);
  await assert.rejects(request('settings',{before:state.props,values}),/изменил/);
  await assert.rejects(request('serverConfig',{section:'rules'}),/основных/);
  await assert.rejects(request('settings',{before:changed.props,values:{'view-distance':'33'}}),/поле/);
  write(rec,{...src,version:'26.4',major:25});
  write(engine,{core:'Vanilla',game:'26.4',major:25,heap:2,minHeap:2,cpu:2});
  const modern=await request('schema');
  assert(!modern.pvp&&!modern['enable-command-block']);
  await assert.rejects(request('settings',{before:{},values:{'enable-command-block':'false'}}),/параметр/);
  await assert.rejects(request('serverRules',{confirm:'RULE',key:'commands',value:'true\nstop'}),/Подтвердите/);
  await assert.rejects(request('serverConfig',{section:'rules',session:'old'}),/Сессия/);
  const settings=await request('serverConfig',{section:'runtime'});
  assert.equal(settings.minimum,25);
  const selected=settings.runtimes.find(x=>x.major===25);
  assert(selected);
  const runtime={confirm:'RUNTIME',proof:settings.proof,runtime:selected.id,heap:2};
  await assert.rejects(request('serverRuntime',{...runtime,heap:1}),/ниже/);
  await assert.rejects(request('serverRuntime',{...runtime,runtime:'install-17'}),/несовместима/);
  await assert.rejects(request('serverRuntime',{...runtime,proof:'stale'}),/изменились/);
  if(!selected.installed){
    await assert.rejects(request('serverRuntime',runtime),/загрузку/);
    if(live)throw Error('Live test requires installed Java 25');
  }else{
    await request('serverRuntime',runtime);
    assert.equal(read(rec).java,selected.path);
  }
  console.log('Settings API passed');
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
  await page.exposeFunction('bridgeCall',data=>['serverConfig','serverRuntime','serverRules','library','catalog','state','schema','log'].includes(data.op)?invoke(data):{ok:false,error:'Disabled in isolated test'});
  await page.addInitScript(()=>{let cb;window.chrome.webview={addEventListener:(name,f)=>cb=f,postMessage:async req=>cb({data:{id:req.id,response:await window.bridgeCall(req)}})}});
  await page.goto('https://panel.example/index.html',{waitUntil:'domcontentloaded'});
  const click=async selector=>page.locator(selector).first().click();
  async function checkLayout(group){
    for(const width of [1440,1024,768,375,1920]){
      await page.setViewportSize({width,height:890});
      const overflow=await page.evaluate(()=>[...document.querySelectorAll('.sc-section, .sc-section .body, #content, #page, .tabs')].filter(e=>e.scrollWidth>e.clientWidth+1).map(e=>e.className));
      assert.deepEqual(overflow,[]);
      if([1440,375].includes(width))await page.screenshot({path:path.join(root,group+'-'+width+'.png'),animations:'disabled'});
    }
  }
  await click('.libraryCard [data-act="selectServer"]');
  await click('[data-page="settings"]');
  await click('[data-name="Java и память"]');
  await page.waitForSelector('[name="heap"]');
  await checkLayout('runtime');
  if(selected.installed){
    await page.fill('input[name=heap]','3');
    await click('#editor button.primary');
    await click('#dialog [data-act="agree"]');
    await page.waitForSelector('#toast:not([hidden])');
    assert.equal(read(rec).heap,3);
    assert.equal(read(engine).heap,3);
    await page.waitForSelector('#editor select[name=runtime]');
  }
  await click('[data-name="Правила мира"]');
  await page.waitForSelector('.sc-section .note');
  if(live){
    await request('start');
    const s=await request('state');
    const rules={section:'rules',session:s.session};
    await assert.rejects(request('serverRuntime',runtime),/работает|занят/);
    await request('serverRules',{session:s.session,key:'pvp',confirm:'RULE',before:'true',value:'false'});
    await assert.rejects(request('serverRules',{session:s.session,key:'pvp',confirm:'RULE',before:'true',value:'false'}),/изменилось/);
    await click('#refreshIcon');
    await page.waitForSelector('[data-live=commands]');
    await checkLayout('rules');
    await click('[data-live=commands]');
    await click('#dialog [data-act=agree]');
    await page.waitForSelector('.sc-rule:nth-child(2) .pill:not(.on)');
    assert.deepEqual((await request('serverConfig',rules)).values,{pvp:'false',commands:'false'});
    console.log('Live rules passed');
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
