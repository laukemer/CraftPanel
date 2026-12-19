'use strict';
// node qa/dualbench25.cjs <base-panel> <candidate-panel> <server-folder> [java.exe]
// Both unmodified bridges share two private Vanilla 26.4 processes. No installation or downloads.
const fs=require('node:fs'),path=require('node:path'),os=require('node:os'),net=require('node:net');
const {randomUUID,createHash}=require('node:crypto'),assert=require('node:assert/strict');
const {spawn,execFileSync}=require('node:child_process'),{createInterface}=require('node:readline');
const {setTimeout:delay}=require('node:timers/promises');
const [base,current,source,runtime]=process.argv.slice(2);
assert(base&&current&&source,'Pass base panel, candidate panel and approved 26.4 source directories');
const panels=[base,current].map(p=>fs.realpathSync.native(p));
assert.notEqual(panels[0],panels[1]);
const java=fs.realpathSync.native(runtime||path.join(source,'runtime','jdk-25.0.5.1+2','bin','java.exe'));
const text=file=>fs.readFileSync(file,'utf8').replace(/^\uFEFF/,'');
const read=file=>JSON.parse(text(file));
const write=(file,data)=>fs.writeFileSync(file,JSON.stringify(data),{flag:'wx'});
const verifyJar=file=>assert.equal(createHash('sha256').update(fs.readFileSync(file)).digest('hex'),
  '1b7108022d738aa558ae4834cc361f9fc0082f63b9d4962f21b191866e62465d');
assert.match(text(path.resolve(java,'../../release')),/^JAVA_VERSION="25(?:\.|")/m);
assert.equal(path.basename(java).toLowerCase(),'java.exe');
assert.deepEqual(text(path.join(source,'eula.txt')).split(/\r?\n/).filter(l=>/^\s*eula\b/i.test(l)).map(l=>l.trim()),['eula=true']);
verifyJar(path.join(source,'server.jar'));
const tmp=fs.realpathSync.native(os.tmpdir()),root=fs.mkdtempSync(path.join(tmp,'cp-dual25-'));
const manager=path.join(root,'manager'),registry=path.join(root,'local','CraftPanel','servers');
const ps=path.join(process.env.SystemRoot,'System32','WindowsPowerShell','v1.0','powershell.exe');
const flags=['-NoProfile','-NonInteractive'];
const env={...process.env,LOCALAPPDATA:path.join(root,'local'),PSModulePath:path.join(path.dirname(ps),'Modules')};
for(const key of ['CURSEFORGE_API_KEY','JAVA_TOOL_OPTIONS','JDK_JAVA_OPTIONS','_JAVA_OPTIONS','CLASSPATH'])delete env[key];
const now=()=>Number(process.hrtime.bigint())/1e6;
const round=n=>+n.toFixed(2);
const summarize=values=>{
  const a=[...values].sort((a,b)=>a-b),mid=a.length>>1;
  return {n:a.length,medianMs:round(a.length%2?a[mid]:(a[mid-1]+a[mid])/2),p95Ms:round(a[Math.ceil(.95*a.length)-1])};
};
let interrupted=false;
for(const signal of ['SIGINT','SIGTERM'])process.on(signal,()=>{interrupted=true});
const check=()=>{if(interrupted)throw Error('Interrupted. Stopping QA servers.')};

function prepareManager(){
  fs.mkdirSync(registry,{recursive:true});
  fs.mkdirSync(path.join(manager,'native'),{recursive:true});
  for(const name of ['Library.ps1','Options.ps1','VersionHistory.ps1','version.txt','native/Common.ps1']){
    fs.copyFileSync(path.join(panels[1],name),path.join(manager,name));
  }
  // The actual server launcher strips ambient Java options. Only its temporary
  // copy adds a JVM-local hosts file so Vanilla cannot resolve public services.
  const src=fs.readFileSync(path.join(panels[1],'Managed.ps1'),'utf8');
  assert(src.includes('-Dfile.encoding=UTF-8 '));
  fs.writeFileSync(path.join(manager,'Managed.ps1'),src.replaceAll('-Dfile.encoding=UTF-8 ','-Dfile.encoding=UTF-8 -Djdk.net.hosts.file=qa-hosts '));
}
async function reserve(){
  const socket=net.createServer(client=>client.destroy());
  await new Promise((ok,fail)=>socket.once('error',fail).listen({host:'127.0.0.1',port:0,exclusive:true},ok));
  return socket;
}
function prepareServer(i,port){
  assert(port>1024&&port!==25565);
  const dir=path.join(root,'vanilla'+i),state=path.join(dir,'.craftpanel'),id=randomUUID().replaceAll('-','');
  fs.mkdirSync(state,{recursive:true});
  for(const name of ['server.jar','eula.txt'])fs.copyFileSync(path.join(source,name),path.join(dir,name));
  verifyJar(path.join(dir,'server.jar'));
  fs.writeFileSync(path.join(dir,'qa-hosts'),'127.0.0.1 localhost\n');
  fs.writeFileSync(path.join(dir,'server.properties'),[
    'server-ip=127.0.0.1','server-port='+port,'online-mode=true','white-list=true','enable-status=true','max-players=1',
    'enable-rcon=false','enable-query=false','view-distance=4','simulation-distance=3','level-name=world','level-seed='+(42+i),''
  ].join('\n'));
  write(path.join(state,'engine.json'),{core:'Vanilla',game:'26.4',major:25,heap:2,cpu:2});
  write(path.join(registry,id+'.json'),{id,path:dir,port,name:'Dual QA '+i,core:'Vanilla',version:'26.4',major:25,
    legacy:false,heap:2,java,jar:'server.jar',argFile:''});
  return {id,dir,port,file:path.join(state,'session.json')};
}
function launch(server){
  const child=spawn(ps,[...flags,'-File','./Managed.ps1'],{cwd:manager,windowsHide:true,stdio:['ignore','ignore','pipe'],
    env:{...env,CRAFT_MODE:'managed',CRAFT_SERVER:server.id,CRAFT_PATH:server.dir}});
  server.child=child;
  child.stderr.on('data',d=>process.stderr.write(d));
  child.once('error',err=>{server.error=err});
}
async function session(server,needReady){
  const until=now()+180000;
  do{
    if(server.error)throw server.error;
    if(server.child.exitCode!==null||server.child.signalCode!==null){
      const log=path.join(server.dir,'logs','panel-launch.log');
      if(!needReady && !server.session)return null;
      if(!needReady)throw Error('QA manager exited before shutdown: '+(server.child.signalCode||server.child.exitCode));
      throw Error('QA startup failed: '+(fs.existsSync(log)?text(log):server.child.exitCode));
    }
    if(fs.existsSync(server.file)){
      const s=read(server.file);
      assert.equal(s.ManagerPid,server.child.pid);
      assert.equal(s.Address,'127.0.0.1');
      assert.match(s.Id,/^[a-f0-9]{32}$/);
      if(!needReady||s.Ready)return s;
    }
    await delay(250);
  }while(now()<until);
  throw Error('Missing private QA session '+server.id);
}

function bridge(panel){
  const child=spawn(ps,[...flags,'-File','./Bridge.ps1'],{cwd:panel,windowsHide:true,env});
  child.stderr.on('data',d=>process.stderr.write(d));
  let pending,closed;
  function finish(err,data){
    if(!pending)return;
    const job=pending;pending=null;clearTimeout(job.timer);
    if(err)job.fail(err);else job.ok(data);
  }
  function abort(err){closed=err;finish(err)}
  child.once('error',abort);
  child.stdin.on('error',abort);
  child.once('close',code=>abort(Error('Bridge closed '+code)));
  createInterface({input:child.stdout}).on('line',line=>{
    try{const r=JSON.parse(line);finish(r.ok?null:Error(r.error),r.data)}
    catch(e){abort(e)}
  });
  const call=(s,op,data={})=>new Promise((ok,fail)=>{
    if(closed)return fail(closed);
    assert(!pending);
    pending={ok,fail,timer:setTimeout(()=>abort(Error('Bridge timed out: '+op)),op==='stop'?310000:30000)};
    child.stdin.write(JSON.stringify({...data,op,sid:s.id})+'\n');
  });
  return {pid:child.pid,call,end:()=>child.stdin.end(),version:text(path.join(panel,'version.txt')).trim()};
}
function snapshot(ids){
  assert(ids.every(id=>Number.isSafeInteger(id)&&id>0));
  const command='$result=@{};Get-Process -Id '+ids.join(',')+' |ForEach-Object {$result[[string]$_.Id]=@{cpuMs=$_.TotalProcessorTime.TotalMilliseconds;rssMiB=$_.WorkingSet64/1MB}};$result|ConvertTo-Json -Compress';
  return JSON.parse(execFileSync(ps,[...flags,'-Command',command],{windowsHide:true,env,encoding:'utf8'}));
}
function verifyState(s,data){
  assert(data.ready&&data.running&&data.managed);
  assert.equal(data.address,'127.0.0.1:'+s.port);
  assert.equal(data.javaPid,s.session.JavaPid);
  assert.equal(data.session,s.session.Id);
  assert.equal(data.count,0);
  assert.equal(data.heap,2);
  assert.equal(data.major,25);
  assert.equal(data.version,'26.4');
  assert(data.ram>0);
}
async function compare(bridges,servers){
  const stats=bridges.map(b=>({version:b.version,states:[],rules:[],cpuSamples:[0,0]}));
  const ids=[...bridges.map(b=>b.pid),...servers.map(s=>s.session.JavaPid)];
  assert.equal(new Set(ids).size,4);
  const section=s=>({section:'mobs',session:s.session.Id});
  const change=(s,on)=>({...section(s),key:'grief',before:String(!on),value:String(on),confirm:'RULE'});
  for(const b of bridges){
    const library=await b.call(servers[0],'library');
    assert.deepEqual(library.entries.filter(e=>e.running).map(e=>e.id).sort(),servers.map(s=>s.id).sort());
    for(const s of servers){
      verifyState(s,await b.call(s,'state'));
      const {values}=await b.call(s,'serverConfig',section(s));
      assert.equal(values.grief,'true');assert.equal(Object.keys(values).length,5);
    }
    await assert.rejects(b.call(servers[0],'serverRules',change(servers[1],false)),/Сессия изменилась/);
  }
  const before=snapshot(ids);
  // Alternate which bridge goes first. Let both monitors exceed their 100 ms CPU threshold.
  for(let n=0;n<24;n++){
    check();await delay(120);
    const i=n%2,s=servers[i];
    for(const k of (n%4<2?[0,1]:[1,0])){
      const t=now(),data=await bridges[k].call(s,'state');
      stats[k].states.push(now()-t);
      verifyState(s,data);
      if(data.cpu!=null){
        assert(Number.isFinite(data.cpu)&&data.cpu>=0);
        stats[k].cpuSamples[i]++;
      }
    }
  }
  const after=snapshot(ids);
  for(let k=0;k<2;k++){
    const pid=bridges[k].pid;
    stats[k].monitorCpuMs=round(after[pid].cpuMs-before[pid].cpuMs);
    stats[k].bridgeRssMiB=round(after[pid].rssMiB);
  }
  // Each bridge toggles each server twice. The other server remains unchanged.
  for(const i of [0,1]){
    for(const k of [i,1-i]){
      const s=servers[i];
      for(const on of [false,true]){
        check();
        const t=now();
        await bridges[k].call(s,'serverRules',change(s,on));
        stats[k].rules.push(now()-t);
        if(!on){
          const peer=servers[1-i];
          assert.equal((await bridges[1-k].call(peer,'serverConfig',section(peer))).values.grief,'true');
        }
      }
    }
  }
  for(const s of servers){
    assert.equal((await bridges[1].call(s,'serverConfig',section(s))).values.grief,'true');
  }
  const results=stats.map(({states,rules,...rest})=>({...rest,state:summarize(states),serverRules:summarize(rules)}));
  console.log(JSON.stringify({base:results[0],candidate:results[1],javaRssMiB:ids.slice(2).map(id=>round(after[id].rssMiB))}));
  assert.deepEqual(stats[1].cpuSamples,[12,12]);
}
async function stop(s){
  if(!s.child)return;
  const active=await session(s,false);
  if(!active)return;
  if(s.session)assert.equal(active.Id,s.session.Id);
  const cleanup=bridge(panels[1]);
  try{
    await cleanup.call(s,'stop',{confirm:active.Id});
    const result=await cleanup.call(s,'state');
    assert(!result.running&&!fs.existsSync(s.file));
    if(s.session)assert(fs.existsSync(path.join(s.dir,'world','level.dat')));
  }finally{cleanup.end()}
}
async function main(){
  const servers=[],bridges=[],reserved=[];
  let success=false;
  console.error('Temporary QA directory',root);
  try{
    prepareManager();
    for(let i=0;i<2;i++){
      const socket=await reserve();
      reserved.push(socket);
      servers.push(prepareServer(i,socket.address().port));
    }
    for(const [i,s] of servers.entries()){
      check();
      await new Promise(resolve=>reserved[i].close(resolve));
      launch(s);
    }
    for(const s of servers)s.session=await session(s,true);
    console.error('Ready on loopback',servers.map(s=>s.port));
    for(const p of panels)bridges.push(bridge(p));
    await compare(bridges,servers);
    success=true;
  }finally{
    for(const socket of reserved)if(socket.listening)socket.close();
    for(const b of bridges)b.end();
    const stopped=await Promise.allSettled(servers.map(stop));
    const failed=stopped.filter(x=>x.status==='rejected');
    if(failed.length)throw new AggregateError(failed.map(x=>x.reason),'Check isolated manager shutdown at '+root);
    if(success){
      assert.equal(path.dirname(fs.realpathSync.native(root)),tmp);
      assert.match(path.basename(root),/^cp-dual25-[A-Za-z0-9_-]+$/);
      fs.rmSync(root,{recursive:true,maxRetries:5,retryDelay:300});
      console.error('Both QA servers stopped and saved. Private test directory removed.');
    }
  }
}
main().catch(err=>{console.error(err);process.exitCode=1});
