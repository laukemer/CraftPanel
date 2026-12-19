'use strict';
// node qa/runtimebench.cjs [app directory] [rounds] [soak seconds] [period ms, 0 for 30 ms pause after each call]
// Only disposable local fixtures. Bridge calls are serialized as in the desktop monitor.
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {spawn,execFileSync}=require('node:child_process'),{createInterface}=require('node:readline');
const assert=require('node:assert/strict');
const temp=fs.realpathSync.native(os.tmpdir());
const root=fs.mkdtempSync(path.join(temp,'cp-speed-')),registry=path.join(root,'CraftPanel','servers');
const panel=path.resolve(process.argv[2]||path.join(__dirname,'../panel')),loops=Number(process.argv[3]||24),soak=Number(process.argv[4]||0);
assert(Number.isSafeInteger(loops)&&loops>0&&Number.isFinite(soak)&&soak>=0);
const period=Number(process.argv[5]||0);
assert(Number.isFinite(period)&&period>=0);
const ps=process.env.SystemRoot+'/System32/WindowsPowerShell/v1.0/powershell.exe';
const opts={windowsHide:true,cwd:panel,env:{...process.env,LOCALAPPDATA:root,PSModulePath:path.dirname(ps)+'/Modules'}};
delete opts.env.CURSEFORGE_API_KEY;
const flags=['-NoProfile','-NonInteractive','-File','./Bridge.ps1'];
fs.mkdirSync(registry,{recursive:true});
const ids=[],logs=[],lines=[];
for(let i=0;i<4;i++){
 const id=(i+1).toString().padStart(32,'0'),dir=path.join(root,'s'+i),log=path.join(dir,'logs','latest.log');
 fs.mkdirSync(path.dirname(log),{recursive:true});
 const entry={id,path:dir,name:'Bench '+i,core:'Vanilla',version:'26.4',major:25,port:39564+i,heap:2,legacy:false,jar:'server.jar',java:'',argFile:''};
 fs.writeFileSync(path.join(registry,id+'.json'),JSON.stringify(entry));
 fs.writeFileSync(path.join(dir,'server.properties'),'level-name=world\nlevel-seed=42\nserver-ip=127.0.0.1\nserver-port='+entry.port+'\nhardcore=true\n');
 const line='[13:07:18] [Server thread/INFO]: <Builder'+i+'> Тест строки '+i+' \u001b[0m\n';
 fs.writeFileSync(log,line.repeat(40000));
 ids.push(id);logs.push(log);lines.push(line);
}
let serial=0;
const last=Array(4).fill('');
function append(i){
 last[i]=' seq-'+(++serial);
 fs.appendFileSync(logs[i],lines[i].trimEnd()+last[i]+'\n');
}
const child=spawn(ps,flags,opts),out=createInterface({input:child.stdout}),q=[];
child.stderr.on('data',d=>process.stderr.write(d.toString().slice(0,200)));
out.on('line',line=>q.shift()(JSON.parse(line)));
const call=(op,i=0)=>new Promise(resolve=>{q.push(resolve);child.stdin.write(JSON.stringify({op,sid:ids[i],name:'latest.log'})+'\n')});
const snap=()=>JSON.parse(execFileSync(ps,['-NoProfile','-NonInteractive','-Command','$p=Get-Process -Id '+child.pid+';@{cpu=$p.TotalProcessorTime.TotalMilliseconds;rss=$p.WorkingSet64;private=$p.PrivateMemorySize64;peak=$p.PeakWorkingSet64;handles=$p.HandleCount}|ConvertTo-Json -Compress'],{...opts,encoding:'utf8'}));
const now=()=>Number(process.hrtime.bigint())/1e6;
const stats={};
const summarize=a=>{a.sort((x,y)=>x-y);return [a[Math.floor(a.length/2)],a[Math.ceil(.95*a.length)-1],1000*a.length/a.reduce((n,x)=>n+x,0)].map(x=>+x.toFixed(2))};
async function test(name,op,rounds,mutate=false,multi=false){
 const times=[];
 for(let n=0;n<rounds;n++){
  const i=multi?n%4:0;
  if(mutate)append(i);
  const t=now(),res=await call(op,i);times.push(now()-t);
  assert(res.ok,res.error);
  if(op==='state'||op==='log'){
   const log=res.data.log||res.data.lines;
   assert.equal(log.length,op==='state'?500:3500);
   assert(log.at(-1).endsWith(last[i]));
   assert(log.at(-1).includes('Builder'+i+'>')&&!log.at(-1).includes('\u001b'));
  }
  if(op==='seedCatalog')assert(res.data.seeds.length>100);
 }
 stats[name]=summarize(times);
}
(async()=>{
 await test('firstLibrary','library',1);
 await test('warmup','state',3);
 stats.before=snap();
 await test('stateSame','state',loops);
 await test('stateAppend','state',loops,true);
 await test('fourServers','state',loops,false,true);
 await test('log3500','log',Math.max(6,loops>>1));
 await test('galleryFirst','seedCatalog',1);
 await test('galleryRepeat','seedCatalog',Math.max(6,loops>>1));
 stats.after=snap();
 if(soak){
   const times=[],start=now(),end=start+soak*1000;
   let checkpoint=start+60000;
   stats.samples=[];
   while(now()<end){
    const i=times.length%4,t=now();append(i);
    const r=await call('state',i);assert(r.ok,r.error);assert(r.data.log.at(-1).includes('Builder'+i+'>'));
    assert(r.data.log.at(-1).endsWith(last[i]));
    times.push(now()-t);
    if(now()>=checkpoint){stats.samples.push(snap());checkpoint+=60000}
    const delay=period?Math.max(0,start+period*times.length-now()):30;
    await new Promise(resolve=>setTimeout(resolve,delay));
   }
   stats.soakCount=times.length;stats.soak=summarize(times);stats.last=snap();
 }
 console.log(JSON.stringify(stats));
})().catch(err=>{console.error(err);process.exitCode=1}).finally(()=>{child.stdin.end()});
child.once('close',code=>{
 if(q.length||code){console.error('Bridge closed',code);process.exitCode=1}
 if(path.dirname(root)===temp && /^cp-speed-[A-Za-z0-9]{6}$/.test(path.basename(root)) && fs.realpathSync.native(root)===root)
  fs.rmSync(root,{recursive:true,maxRetries:3});
});
child.on('error',err=>{console.error(err.message);process.exitCode=1});
