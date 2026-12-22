'use strict';
// node qa/listing-live.cjs <panel> <approved Vanilla 26.4 folder> [java.exe]
// Read the existing EULA and JAR only. No user world, registry, port or launch settings.
const fs=require('node:fs'),path=require('node:path'),os=require('node:os'),net=require('node:net');
const assert=require('node:assert/strict'),{randomUUID,createHash}=require('node:crypto');
const {execFileSync}=require('node:child_process');
const [panel,source,runtime]=process.argv.slice(2);
assert(panel&&source,'Pass panel and an approved Vanilla 26.4 server directory');
const java=fs.realpathSync.native(runtime||path.join(source,'runtime','jdk-25.0.5.1+2','bin','java.exe'));
const text=file=>fs.readFileSync(file,'utf8').replace(/^\uFEFF/,'');
const write=(file,data)=>fs.writeFileSync(file,JSON.stringify(data),{flag:'wx'});
assert.equal(path.basename(java).toLowerCase(),'java.exe');
assert.match(text(path.resolve(java,'../../release')),/^JAVA_VERSION="25(?:\.|")/m);
const eula=text(path.join(source,'eula.txt'));
assert.deepEqual(eula.split(/\r?\n/).filter(l=>/^\s*eula\b/i.test(l)).map(l=>l.trim()),['eula=true']);
const jar=fs.readFileSync(path.join(source,'server.jar'));
assert.equal(createHash('sha256').update(jar).digest('hex'),
  '1b7108022d738aa558ae4834cc361f9fc0082f63b9d4962f21b191866e62465d');

const tmp=fs.realpathSync.native(os.tmpdir()),root=fs.mkdtempSync(path.join(tmp,'cp-listing-'));
const cwd=path.join(root,'panel'),dir=path.join(root,'vanilla'),state=path.join(dir,'.craftpanel');
const local=path.join(root,'local'),registry=path.join(local,'CraftPanel','servers');
const id=randomUUID().replaceAll('-',''),session=path.join(state,'session.json');
const ps=path.join(process.env.SystemRoot,'System32','WindowsPowerShell','v1.0','powershell.exe');
const flags=['-NoProfile','-NonInteractive'];
const env={...process.env,LOCALAPPDATA:local,PSModulePath:path.join(path.dirname(ps),'Modules')};
for(const key of ['CURSEFORGE_API_KEY','JAVA_TOOL_OPTIONS','JDK_JAVA_OPTIONS','_JAVA_OPTIONS','CLASSPATH'])delete env[key];
const options={cwd,windowsHide:true,env,encoding:'utf8',timeout:30000};

async function privatePort(){
  const socket=net.createServer(client=>client.destroy());
  await new Promise((ok,fail)=>socket.once('error',fail).listen({host:'127.0.0.1',port:0,exclusive:true},ok));
  const {port}=socket.address();
  await new Promise(resolve=>socket.close(resolve));
  assert(port>1024&&port!==25565);
  return port;
}
function prepare(port){
  for(const p of [registry,state,path.join(cwd,'native')])fs.mkdirSync(p,{recursive:true});
  for(const name of ['Bridge.ps1','Vault.ps1','Library.ps1','Options.ps1','Read.ps1','Listing.ps1',
      'VersionHistory.ps1','version.txt','native/Common.ps1','native/Diagnostics.ps1','native/Archive.ps1']){
    fs.copyFileSync(path.join(panel,name),path.join(cwd,name));
  }
  // Restrict name resolution in the private JVM as in dualbench25. Leave Bridge intact.
  const launcher=fs.readFileSync(path.join(panel,'Managed.ps1'),'utf8');
  assert(launcher.includes('-Dfile.encoding=UTF-8 '));
  fs.writeFileSync(path.join(cwd,'Managed.ps1'),launcher.replaceAll('-Dfile.encoding=UTF-8 ','-Dfile.encoding=UTF-8 -Djdk.net.hosts.file=qa-hosts '));
  fs.writeFileSync(path.join(dir,'qa-hosts'),'127.0.0.1 localhost\n');
  fs.writeFileSync(path.join(dir,'server.jar'),jar);
  fs.writeFileSync(path.join(dir,'eula.txt'),eula);
  fs.writeFileSync(path.join(dir,'server.properties'),[
    'server-ip=127.0.0.1','server-port='+port,'online-mode=true','white-list=true','enable-status=true','max-players=1',
    'enable-rcon=false','enable-query=false','view-distance=4','simulation-distance=3','level-name=world','level-seed=42','motd=Before',''
  ].join('\n'));
  write(path.join(state,'engine.json'),{core:'Vanilla',game:'26.4',major:25,heap:2,cpu:2});
  write(path.join(registry,id+'.json'),{id,path:dir,port,name:'Listing QA',core:'Vanilla',version:'26.4',major:25,
    legacy:false,heap:2,java,jar:'server.jar',argFile:''});
}

function call(op,data={}){
  const input=JSON.stringify({...data,op,sid:id})+'\n';
  const timeout=op==='start'?210000:op==='stop'?440000:30000;
  const result=JSON.parse(execFileSync(ps,[...flags,'-File','./Bridge.ps1'],{...options,input,timeout}));
  if(!result.ok)throw Error(op+': '+result.error);
  return result.data;
}
function drawing(script){
  const command="$ErrorActionPreference='Stop';[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false);Add-Type -AssemblyName System.Drawing;"+script;
  return execFileSync(ps,[...flags,'-Command',command],options).trim();
}
function fixture(){
  return 'data:image/png;base64,'+drawing(`
    $image=[Drawing.Bitmap]::new(64,64)
    $stream=[IO.MemoryStream]::new()
    try {
      $image.SetPixel(0,0,[Drawing.Color]::Red)
      $image.SetPixel(63,63,[Drawing.Color]::Blue)
      $image.Save($stream,[Drawing.Imaging.ImageFormat]::Png)
      [Convert]::ToBase64String($stream.ToArray())
    } finally { $image.Dispose(); $stream.Dispose() }
  `);
}
function ping(port){
  // Read the advertised image, not server-icon.png. PNG re-encoding may change the bytes.
  return JSON.parse(drawing(`
    . ./native/Diagnostics.ps1 -DeferredContext
    $ServerPort=${port}
    $Utf=[Text.UTF8Encoding]::new($false)
    $reply=Get-McStatus '127.0.0.1'
    if($reply.favicon -cnotmatch '^data:image/png;base64,(iVBORw0KGgo[A-Za-z0-9+/=]+)$'){throw 'Missing PNG in status'}
    $stream=[IO.MemoryStream]::new([Convert]::FromBase64String($Matches[1]))
    try {
      $image=[Drawing.Bitmap]::new($stream)
      try {
        @{
          version=$reply.version.name; description=$reply.description
          width=$image.Width; height=$image.Height
          first=$image.GetPixel(0,0).ToArgb().ToString('X8')
          last=$image.GetPixel(63,63).ToArgb().ToString('X8')
        } | ConvertTo-Json -Compress -Depth 8
      } finally { $image.Dispose() }
    } finally { $stream.Dispose() }
  `));
}

async function main(){
  console.error('Temporary QA directory',root);
  const port=await privatePort();
  prepare(port);
  const before=call('listingInfo');
  assert.equal(before.motd,'Before');
  assert(before.proof&&!before.icon);
  const motd='§aПривет из CraftPanel\nВторая строка, ёж!';
  call('listingSave',{proof:before.proof,motd,icon:fixture(),confirm:'LISTING'});
  const saved=call('listingInfo');
  assert.equal(saved.motd,motd);
  assert.match(saved.icon,/^data:image\/png;base64,/);
  assert.match(text(path.join(dir,'server.properties')), /^server-ip=127\.0\.0\.1$/m);
  try{
    call('start');
    const running=call('state');
    assert(running.running&&running.ready&&running.managed);
    assert.equal(running.address,'127.0.0.1:'+port);
    assert.equal(running.session,JSON.parse(text(session)).Id);
    // Vanilla writes defaults and a timestamp to server.properties during boot.
    const active=call('listingInfo');
    assert.equal(active.motd,motd);
    assert.throws(()=>call('listingSave',{proof:active.proof,motd:'Blocked',icon:'',confirm:'LISTING'}),/listingSave:/);
    assert.equal(call('listingInfo').proof,active.proof);
    const {description,...icon}=ping(port);
    assert.equal(typeof description==='string'?description:description.text,motd);
    assert.deepEqual(icon,{version:'26.4',width:64,height:64,first:'FFFF0000',last:'FF0000FF'});
  }finally{
    if(fs.existsSync(session))call('stop',{confirm:JSON.parse(text(session)).Id});
  }
  assert(!fs.existsSync(session)&&!call('state').running);
  assert(fs.existsSync(path.join(dir,'world','level.dat')));
  assert.equal(fs.realpathSync.native(root),root);
  assert.equal(path.dirname(root),tmp);
  assert.match(path.basename(root),/^cp-listing-[A-Za-z0-9_-]+$/);
  fs.rmSync(root,{recursive:true,maxRetries:5,retryDelay:300});
  console.log('Vanilla 26.4 server list ping passed: Cyrillic MOTD, decoded 64x64 PNG and clean shutdown.');
}
main().catch(err=>{console.error(err);process.exitCode=1});
