'use strict';
const fs=require('node:fs'),path=require('node:path'),net=require('node:net'),crypto=require('node:crypto'),spawn=require('node:child_process').spawn;
const rows=require('./itemsTest.cjs');
const dir=path.join(__dirname,'items','inventory');
const cmd=window.ItemStudio.makeGive;
if(crypto.createHash('sha256').update(fs.readFileSync(path.join(dir,'server.jar'))).digest('hex')!=='1b7108022d738aa558ae4834cc361f9fc0082f63b9d4962f21b191866e62465d')throw Error('wrong fixture hash');
if(!fs.readFileSync(path.join(dir,'eula.txt'),'utf8').match(/^eula=true$/m))throw Error('missing fixture EULA');
const host='127.0.0.1',port=31597,name='ItemTestUser';
fs.writeFileSync(path.join(dir,'server.properties'),[
 'server-ip='+host,'server-port='+port,'level-name=ItemInventory','view-distance=3','simulation-distance=3','max-players=1',
 'online-mode=false','network-compression-threshold=-1','enforce-secure-profile=false','white-list=false','enable-query=false','enable-rcon=false',
 'spawn-protection=0','generate-structures=false','enable-code-of-conduct=false','enable-status=false'
].join('\n')+'\n');
const child=spawn(process.argv[2],['-Xms256M','-Xmx1500M','-XX:ActiveProcessorCount=4','-jar','server.jar','nogui'],{cwd:dir,windowsHide:true,stdio:'pipe'});
const output=fs.createWriteStream(path.join(dir,'inventory.log'));
let ready=false,stopped=false,sent=false,client;
function stop(){
  if(!stopped){stopped=true;if(!child.stdin.destroyed)child.stdin.end('stop\n')}
}
const timeout=setTimeout(stop,65000);
child.stdout.setEncoding('utf8');
child.stdout.on('data',data=>{
 output.write(data);
 if(!ready && data.includes('Done (')){
   ready=true;
   login();
 }
 if(!sent&&data.includes(name+' joined the game')){
   sent=true;
   const commands=['clear '+name,...rows.map(([d,m])=>cmd(name,d,'26.4',m)),'data get entity '+name+' Inventory'];
   child.stdin.write(commands.join('\n')+'\n');
   setTimeout(stop,3000);
 }
});
child.stderr.on('data',data=>output.write(data));
child.on('close',code=>{clearTimeout(timeout);client?.destroy();output.end(()=>{
 const logs=fs.readFileSync(path.join(dir,'inventory.log'),'utf8');
 const lines=logs.split('\n');
 const given=lines.filter(l=>l.includes('Gave ')&&l.includes('to '+name));
 const inventory=lines.find(l=>l.includes('entity data:')&&l.includes(name))||'';
 const required=['minecraft:sharpness','minecraft:damage','minecraft:custom_name','minecraft:custom_data','minecraft:dyed_color','minecraft:container','minecraft:stored_enchantments','minecraft:fireworks','minecraft:attribute_modifiers','minecraft:potion_contents','minecraft:written_book_content','minecraft:profile','minecraft:charged_projectiles','minecraft:bundle_contents','minecraft:instrument','minecraft:custom_model_data'];
 const missing=required.filter(k=>!inventory.includes(k));
 const found=rows.filter(([d])=>inventory.includes('id: "'+d.id+'"')).length;
 console.log({code,ready,sent,confirmed:given.length,found,missing,slots:(inventory.match(/Slot:/g)||[]).length});
 console.log(lines.filter(l=>l.includes('/ERROR')||l.includes('Invalid')||l.includes('<--')||l.includes('Malformed')||l.includes('lost connection')).slice(-10).join('\n'));
 if(code!==0||!sent||given.length!==rows.length||found!==rows.length||missing.length||(inventory.match(/Slot:/g)||[]).length!==rows.length)process.exitCode=1;
})});
function vint(value){
  const bytes=[];do{const b=value&127;value>>>=7;bytes.push(value?b|128:b)}while(value);return Buffer.from(bytes);
}
function decode(b){
  let n=0;for(let i=0;i<5;i++){if(i>=b.length)return null;n|=(b[i]&127)<<(7*i);if(!(b[i]&128))return [n,i+1]}
  throw Error('Invalid frame');
}
function str(s){const bytes=Buffer.from(s);return Buffer.concat([vint(bytes.length),bytes])}
function login(){
 let state='login',pending=Buffer.alloc(0);
 client=net.createConnection({host,port});
 const send=(id,...parts)=>{
    const data=Buffer.concat([vint(id),...parts]);client.write(Buffer.concat([vint(data.length),data]));
 };
 client.on('connect',()=>{
    const p=Buffer.alloc(2);p.writeUInt16BE(port);
    send(0,vint(778),str(host),p,vint(2));send(0,str(name),Buffer.from('00112233445546778899aabbccddeeff','hex'));
 });
 client.on('error',e=>{console.error(e.message);stop()});
 client.on('close',()=>{if(!sent)stop()});
 client.on('data',chunk=>{
  pending=Buffer.concat([pending,chunk]);
  while(pending.length){
   const header=decode(pending);if(!header)return;
   const [length,offset]=header;if(length<1||length>2097152)throw Error('bad packet length');
   if(pending.length<length+offset)return;
   const packet=pending.subarray(offset,offset+length);pending=pending.subarray(offset+length);
   const [id,n]=decode(packet),body=packet.subarray(n);
   if(state==='login'){
    console.log('login',id,body.length);
    if(id===6)send(5);
    else if(id===2){send(3);state='config'}
    else if(id===0){console.log(body.toString('utf8').slice(0,200));stop()}
   }else if(state==='config'){
    if(id===15)send(7,Buffer.from([0]));
    else if(id===4)send(4,body);
    else if(id===5)send(5,body);
    else if(id===3){send(3);state='play'}
    else if(id===2){console.log(body.toString('utf8').slice(0,200));stop()}
   }else{
    if(id===74){const [seq,idx]=decode(body);send(0,vint(seq),body.subarray(idx,idx+24),body.subarray(idx+48,idx+56));send(44)}
    else if(id===46)send(28,body);
    else if(id===33){console.log(body.toString('utf8').slice(0,100));stop()}
   }
  }
 });
}
