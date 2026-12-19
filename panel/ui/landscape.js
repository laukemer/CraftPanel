// A fixed, low-resolution panorama. No animation loop or network assets.
function drawLandscape(canvas) {
  const g=canvas.getContext('2d'), w=canvas.width=568,h=canvas.height=132;
  let seed=3819;
  const rand=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
  const rect=(x,y,a,b,color)=>{g.fillStyle=color;g.fillRect(Math.floor(x),Math.floor(y),Math.ceil(a),Math.ceil(b))};
  const grad=(y,y2,colors)=>{
    const fill=g.createLinearGradient(0,y,0,y2);
    colors.forEach((v,i)=>fill.addColorStop(i/(colors.length-1),v));
    return fill;
  };
  rect(0,0,w,h,grad(0,86,['#535b92','#8f79a0','#ec9686','#ffbe82','#ffd69b']));
  const sun=396;
  const glow=g.createRadialGradient(sun,48,4,sun,48,81);
  glow.addColorStop(0,'#fff5b4');glow.addColorStop(.24,'#ffc177af');glow.addColorStop(.64,'#ffb77948');glow.addColorStop(1,'#ffbb7500');
  rect(290,0,220,110,glow);
  for(let n=0;n<65;n++) {
    const x=rand()*w,y=rand()*35;
    if(rand()>.36)rect(x,y,1,1,'#ffeadd9c');
  }
  for(const [x,y,a] of [[253,24,61],[308,11,45],[334,26,38],[425,16,67],[479,7,31],[483,31,76],[355,41,20],[374,53,35],[201,9,47]]) {
    for(let i=0;i<8;i++){
      const b=rand()*a*.66,yy=y+rand()*6;
      rect(x+b,yy,rand()*a*.63,2+rand()*3,'#eb96989c');
      rect(x+b-2,yy+4,rand()*a*.44,1,'#ffd5a491');
    }
    rect(x-5,y+9,a*.85,1,'#ffcf99b8');
  }
  rect(sun-10,37,20,20,'#fff6bb');
  rect(sun-9,38,18,18,'#fffbd9');
  rect(sun-17,53,15,1,'#ffd794');
  rect(sun+6,47,19,1,'#ffe6b6');
  const ridge=(x,nodes)=>{
    let i=1;
    while(i<nodes.length-1 && x>nodes[i][0])i++;
    const [x0,y0]=nodes[i-1],[x1,y1]=nodes[i];
    return y0+(y1-y0)*(x-x0)/(x1-x0);
  };
  const peaks=[[0,70],[234,30],[274,58],[315,22],[351,58],[365,50],[398,75],[438,45],[458,55],[501,19],[534,50],[568,31]];
  for(let x=0;x<w;x+=3){
    const y=2*Math.floor((ridge(x,peaks)+Math.sin(x*.31)*2+rand()*3)/2);
    rect(x,y,3,106-y,'#a77386');
    rect(x,y+rand()*7,3,102-y,'#936982');
  }
  function mountain(cx,top,span,reverse) {
    for(let dx=-span;dx<=span;dx+=3) {
      const x=cx+dx, y=Math.floor((top+Math.abs(dx)*.79+Math.sin(dx*.24)*2+rand()*4)/2)*2;
      if(y>90) continue;
      rect(x,y,3,100-y,'#544f78');
      const cap=top+13+Math.sin(dx*.43)*4+rand()*6;
      for(let j=y;j<=90;j+=2){
        const f=(j-top)*.34+Math.sin(j*.32)*1.5;
        const light=dx*reverse+f>0;
        const stripe=Math.sin((dx*reverse-(j-top)*.76)*.39)+rand()*.63;
        let c=light?(stripe>.3?'#ae737c':'#d68478'):(stripe>.8?'#686087':'#514e75');
        if(j<cap-Math.abs(dx)*.18) c=light?(stripe>.4?'#ffd3a0':'#ffb391'):(stripe>.4?'#afa0b3':'#95869e');
        else if(j<cap+9 && stripe>1.2) c=light?'#f3977a':'#827594';
        if(j>71 && rand()>.35)c='#65567e';
        rect(x,j,3,2,c);
      }
    }
  }
  mountain(275,34,72,1);mountain(322,26,67,1);
  mountain(481,37,63,-1);mountain(520,19,73,-1);
  const pine=(x,y,a,c,d)=>{
    rect(x-1,y-a,2,a,c);
    for(let j=2;j<a*.88;j+=2){
      const size=Math.floor(j*.23*(.8+rand()*.4))+(j%6===0?1:0);
      rect(x-size,y-a+j,size*2+1,2,c);
      if(d && size>2) rect(x-size,y-a+j,size*.7,1,d);
    }
  };
  const lake=91;
  for(let i=0;i<3;i++){
    const colors=['#705173','#49456b','#293951'];
    for(let x=0;x<w;x+=2) {
      const y=Math.min(90,Math.round(78+i*6+5*Math.sin(x*.048+i*3)+4*Math.cos(x*.023+i*5)+rand()*2 - Math.abs(x-391)*.086));
      rect(x,y,2,Math.max(1,lake-y),colors[i]);
      if(rand()>.47)pine(x,y+2,3+rand()*(4+i*4),colors[i]);
    }
  }
  g.save();g.beginPath();g.rect(0,lake,w,h-lake);g.clip();
  g.translate(0,lake*2);g.scale(1,-1);g.drawImage(canvas,0,0);g.restore();
  rect(0,lake,w,h-lake,grad(lake,h,['#c37681bc','#545585bd','#253e61f1']));
  for(let i=0;i<450;i++){
    const x=rand()*w,y=lake+rand()*44;
    rect(x,y,2+rand()*11,1,rand()>.42?'#ffc18a42':'#34416677');
  }
  for(let i=0;i<88;i++){
    const y=lake+rand()*40, b=(y-lake)*.88+8;
    rect(sun+rand()*b-b*.5-5,y,rand()*12+1,1,rand()>.45?'#ffe9ac':'#ffa1749c');
  }
  for(const [x,y] of [[370,32],[379,29],[428,37],[435,32]]){
    rect(x,y,2,1,'#654359');rect(x+2,y+1,2,1,'#654359');rect(x+4,y,2,1,'#654359');
  }
  for(let x=0;x<w;x+=3){
    if(x>350&&x<438)continue;
    const y=x<350?102-(350-x)*.24:108-(x-438)*.22;
    rect(x,y,3,5,'#182d42');
    rect(x,y-2,3,3,'#334450');
    if(x<333||x>456)pine(x,y,4+rand()*22,'#1c344b','#334456');
    if(x<332 || x>455)rect(x,y+4,3,h-y,'#132437');
  }
  for(const [x,y,a] of [[256,87,68],[281,94,58],[303,102,47],[320,105,35],[446,107,21],[459,104,39],[523,101,64],[540,102,85],[561,102,58]])pine(x,y,a,'#12273c','#20374b');
  function cabin(x,y){
    rect(x-4,y,49,3,'#0c1929');rect(x,y-18,40,18,'#482b37');
    for(let i=1;i<17;i+=3)rect(x,y-i,40,1,'#67363a');
    rect(x,y-18,17,18,'#733e38');
    rect(x+29,y-30,5,13,'#392731');
    for(let i=0;i<8;i++)rect(x+30+Math.round(Math.sin(i*.65)*2)+i,y-32-i*2,3+i*.55,2,'#d7abad55');
    for(let i=0;i<10;i++){
      rect(x+8-i*1.35,y-30+i*1.6,25+i*2.7,3,'#1b2133');
      rect(x+8-i*1.35,y-30+i*1.6,i*2.7,3,'#402935');
      rect(x+8-i*1.35,y-30+i*1.6,3,2,'#d68561');
    }
    rect(x+7,y-21,4,4,'#ffb65f');
    rect(x+6,y-11,6,11,'#211d28');
    for(let k of [20,30]){
      rect(x+k,y-12,7,8,'#2d212f');rect(x+k+1,y-11,5,6,'#ffbe62');
      rect(x+k+3,y-11,1,6,'#9b5031');rect(x+k+1,y-9,5,1,'#ab5032');
    }
    rect(x-2,y-3,18,3,'#af5c3a');
    rect(x-5,y-1,24,2,'#80402f');
    rect(x-8,y+1,30,2,'#4e2e31');
    const light=g.createRadialGradient(x+2,y-6,1,x+2,y-6,14);
    light.addColorStop(0,'#ffaf37d9');light.addColorStop(1,'#ff5b1200');
    rect(x-12,y-20,28,28,light);rect(x+1,y-9,2,3,'#fff2a1');
  }
  cabin(471,101);
  for(let x=450;x<w;x+=4){
    const y=108+Math.sin(x*.15)*1.7;
    rect(x,y,4,h-y,'#0c1a2c');rect(x,y,4,2,'#293746');
    if(x>504&&rand()>.5)pine(x,y+4,5+rand()*29,'#0d1d2c');
  }
  for(let x=0;x<w;x+=4){
    if(x>365 && x<456)continue;
    const y=x<365?128-(365-x)*.37+3*Math.sin(x*.13):132-(x-456)*.21;
    rect(x,y,4,h-y+1,'#0c1826');
    if(rand()>.5)rect(x,y-2,3,3,'#122334');
    if(x<331&&rand()>.75)pine(x,y+2,7+rand()*43,'#0b1724');
  }
}
