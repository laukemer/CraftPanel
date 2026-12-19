const assert=require('node:assert/strict'),fs=require('fs'),path=require('path'),spawn=require('child_process').spawn;
global.window={};
require('../panel/ui/items.js');
const {initial,compile,makeGive}=window.ItemStudio;
const test=(id,data,meta={})=>[Object.assign(initial('minecraft:'+id),data),meta];
const rows=[
 test('diamond_sword',{name:'Клинок "бури"',colored:true,bold:true,left:530,lore:'Первая строка\nВторая',enchants:[{key:'sharpness',level:5},{key:'mending',level:1}],unbreakable:true,model:5,glint:'on',rarity:'rare',attributes:[{key:'attack_damage',amount:3,op:0,slot:'mainhand'}],raw:'{source:"items"}'},{durability:1561}),
 test('potion',{potion:'healing',effects:[{key:'speed',level:2,seconds:10}]}),
 test('leather_helmet',{tintEnabled:true,trim:'coast',trimMaterial:'iron'}),
 test('shulker_box',{contents:[{slot:1,id:'minecraft:emerald',count:3}]}),
 test('written_book',{author:'Alice',bookTitle:'Загадка',pages:'Первая\n---\nВторая'}),
 test('writable_book',{pages:'Chapter 1'}),
 test('player_head',{owner:'Notch'}),
 test('firework_star',{explode:true,trail:true,twinkle:true}),
 test('firework_rocket',{explode:true,flight:3}),
 test('enchanted_book',{enchants:[{key:'unbreaking',level:3}]}),
 test('suspicious_stew',{effects:[{key:'speed',level:1,seconds:4}]}),
 test('crossbow',{contents:[{slot:1,id:'minecraft:arrow',count:1}]},{slots:3,ammo:true}),
 test('bundle',{contents:[{slot:1,id:'minecraft:emerald',count:3}]},{bundle:true}),
 test('goat_horn',{horn:'dream_goat_horn'}),
 test('stone',{components:[{key:'custom_name',value:'{text:"Stone"}'}]}),
 test('apple',{model:0,raw:'{custom:1b}'})
];
for(const version of ['1.20.4','1.20.5','1.21.4','1.21.5','26.4']) {
 const [d,meta]=rows[0],cmd=makeGive('Tester',d,version,meta);
 assert.ok(cmd.startsWith('give Tester minecraft:diamond_sword'));
 assert.ok(!cmd.includes('\n'));assert.ok(cmd.includes(version==='1.20.4'?'Enchantments:':'minecraft:enchantments='));
}
assert.throws(()=>makeGive('@a',initial('minecraft:stone'),'26.4'));
assert.throws(()=>compile({...initial('minecraft:stone'),raw:'{}]\nstop'},'26.4'));
assert.throws(()=>compile({...initial('minecraft:stone'),components:[{key:'lore',value:'[]],'}]},'26.4'));
assert.throws(()=>compile({...initial('minecraft:stone'),components:[{key:'lore',value:'{}],'}]},'26.4'));
assert.throws(()=>compile({...initial('minecraft:stone'),enchants:[{key:'sharpness',level:-1}]},'26.4'));
console.log('Version dispatch: 5, rejected invalid payloads: 5');
if(require.main!==module){ module.exports=rows; return }
if(process.argv[2]!=='--server')process.exit(0);
const dir=path.join(__dirname,'items');
const java=process.argv[3];
const child=spawn(java,['-Xms256M','-Xmx1500M','-XX:ActiveProcessorCount=4','-jar','server.jar','nogui'],{cwd:dir,windowsHide:true,stdio:'pipe'});
const output=fs.createWriteStream(path.join(dir,'commands.log'));
let ready=false;
const timeout=setTimeout(()=>{child.stdin.end('stop\n')},95000);
child.stdout.setEncoding('utf8');
child.stdout.on('data',data=>{
 output.write(data);
 if(!ready && data.includes('Done (')){
   ready=true;
   const commands=['forceload add 0 0','setblock 0 100 0 minecraft:air','setblock 0 100 0 minecraft:chest'];
   rows.forEach(([d,meta],i)=>{
     const item=compile(d,'26.4',meta);
     commands.push('item replace block 0 100 0 container.'+i+' with '+item+' 1');
     commands.push(makeGive('ItemTestUser',d,'26.4',meta));
   });
   commands.push('data get block 0 100 0 Items','stop');
   child.stdin.end(commands.join('\n')+'\n');
 }
});
child.stderr.on('data',data=>output.write(data));
child.on('close',code=>{clearTimeout(timeout);output.end(()=>{
 const logs=fs.readFileSync(path.join(dir,'commands.log'),'utf8');
 const changed=(logs.match(/Replaced 1 slot|Replaced a slot|Replaced slot/ig)||[]).length;
 console.log('Exit code',code,'Parsed blocks',changed,'Parsed give commands',(logs.match(/No player was found|No entity was found/gi)||[]).length);
 console.log(logs.split('\n').filter(l=>l.includes('ERROR')||l.includes('Invalid')||l.includes('<--')||l.includes('Malformed')).slice(-10).join('\n'));
 if(code!==0||!ready||changed!==rows.length||(logs.match(/No player was found|No entity was found/gi)||[]).length!==rows.length||logs.includes('/ERROR]'))process.exitCode=1;
})});
