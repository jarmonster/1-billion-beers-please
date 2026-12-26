// ---------- C: tape and marker, all drawn here (640x400, 12 steps a second) ----------
const INK='#1a1217',CREAM='#ede3c2',YEL='#ffcc14',P1='#e8b23a',P2='#4fb3d9';
function rnd(s){return function(){s=(s*16807+11)%2147483647;return (s%10000)/10000}}
function hard(c){const x=c.getContext('2d'),d=x.getImageData(0,0,c.width,c.height),a=d.data;for(let i=3;i<a.length;i+=4)a[i]=a[i]>120?255:0;x.putImageData(d,0,0);return c}
function cv(w,h){const c=document.createElement('canvas');c.width=w;c.height=h;return c}
// one torn strip, baked at its angle so that every pixel is hard
function strip(w,h,rot,col,seed,text){
  const D=Math.ceil(Math.hypot(w,h))+8,c=cv(D,D),x=c.getContext('2d'),r=rnd(seed*97+5),n=Math.max(3,h/4|0);
  x.translate(D/2,D/2);x.rotate(rot);x.beginPath();
  for(let i=0;i<=n;i++)x.lineTo(w/2-(i%2)*2-r()*3,-h/2+h*i/n);
  for(let i=0;i<=n;i++)x.lineTo(-w/2+(i%2)*2+r()*3,h/2-h*i/n);
  x.closePath();x.fillStyle=col;x.fill();x.save();x.clip();
  for(let i=-w/2;i<w/2;i+=2+(r()*3|0)){x.fillStyle=r()<.5?'rgba(120,80,30,.10)':'rgba(255,255,255,.16)';x.fillRect(i,-h/2,1,h)}   // crepe
  x.fillStyle='rgba(255,255,255,.35)';x.fillRect(-w/2,-h/2,w,1.5);x.fillStyle='rgba(90,50,20,.28)';x.fillRect(-w/2,h/2-2,w,2);
  for(let i=0;i<w/70;i++){x.fillStyle='rgba(120,80,30,.13)';x.fillRect(-w/2+r()*w,-h/2,1+r()*2,h)}
  x.restore();
  if(text){x.fillStyle=INK;x.font='21px Impact,"Arial Black"';x.textAlign='center';x.textBaseline='middle';try{x.letterSpacing='1px'}catch(e){}x.fillText(text,0,1.5)}
  hard(c);
  const s=cv(D,D),y=s.getContext('2d');y.drawImage(c,0,0);y.globalCompositeOperation='source-in';y.fillStyle='rgba(15,5,10,.5)';y.fillRect(0,0,D,D);
  return {c,s,D};
}
function ease(u){u=Math.min(1,Math.max(0,u));return u*u*(3-2*u)}
function makeC(img){
  const S=[],ST=[];
  // [at, x, y, w, h, angle, colour, comes from]
  const put=(t,x,y,w,h,rot,col,dx,text)=>S.push({t,x,y,dx,...strip(w,h,rot,col,S.length+3,text)});
  put(.95,320,310,380,26,.004,CREAM,0);S[0].roll=1;
  const ws=[[282,.012],[259,-.014],[236,.01],[213,-.008],[190,.016],[167,-.012]];
  ws.forEach((q,i)=>put(1.35+i*.2,320+(i%2?2:-3),q[0],238-(i%3)*3,26,q[1],CREAM,i%2?260:-260));
  put(2.55,320,145,186,25,.01,CREAM,-240);put(2.68,321,123,124,25,-.012,CREAM,240);put(2.80,320,102,62,24,.01,CREAM,-200);
  put(2.98,392,96,58,24,Math.PI/2+.05,CREAM,130);
  put(3.2,246,121,206,25,-.585,YEL,-260);put(3.42,394,121,206,25,.585,YEL,260);
  put(.12,320,352,300,30,-.012,YEL,-420,'The house is being built...');
  const box=(x,y,w,h)=>[[x,y+h],[x+1,y],[x+w,y-1],[x+w-1,y+h+1],[x-1,y+h]];
  const add=(t,d,pts,col,w)=>ST.push({t,d,pts,col:col||INK,w:w||3});
  add(3.75,.26,[[302,303],[301,247],[340,246],[341,303]]);add(4.02,.08,[[331,276],[334,277],[332,279]],INK,4);
  const W=[[222,184],[376,184],[222,242],[376,242]];
  W.forEach((p,i)=>{const t=4.14+i*.22;add(t,.14,box(p[0],p[1],42,34));add(t+.14,.07,[[p[0]+21,p[1]],[p[0]+20,p[1]+34],[p[0]+20,p[1]+17],[p[0],p[1]+17],[p[0]+42,p[1]+16]],INK,2)});
  const len=p=>{let l=0;for(let i=1;i<p.length;i++)l+=Math.hypot(p[i][0]-p[i-1][0],p[i][1]-p[i-1][1]);return l};
  const c=cv(640,400),x=c.getContext('2d');x.imageSmoothingEnabled=false;
  let boil=0;
  function line(p,k,col,w,seed,jit){   // hard 'marker' stamps along the line; its wobble changes three times a second
    let L=len(p)*k,r=rnd((seed*31+boil*7+3)|0),j=jit==null?1.1:jit,q=p.map(a=>[a[0]+(r()-.5)*2*j,a[1]+(r()-.5)*2*j]),end=q[0];x.fillStyle=col;
    for(let i=1;i<q.length&&L>0;i++){const a=q[i-1],b=q[i],l=Math.hypot(b[0]-a[0],b[1]-a[1]),n=Math.max(1,l/1.2);
      for(let s=0;s<=n&&s*1.2<=L+1.2;s++){const X=Math.round(a[0]+(b[0]-a[0])*s/n-w/2),Y=Math.round(a[1]+(b[1]-a[1])*s/n-w/2);
        if(w<4)x.fillRect(X,Y,w,w);else{x.fillRect(X,Y+1,w,w-2);x.fillRect(X+1,Y,w-2,w)}end=[X+w/2,Y+w/2]}
      L-=l}
    return end}
  function man(X,Y,s,beat,col,w,seed){   // a dancing stick figure, feet at X,Y
    const up=beat%2,h=[X+(up?2:-2)*s,Y-25*s+(up?0:2)*s],hip=[X+(up?-2:2)*s,Y-10*s],a=up?-1:1;
    line([[X-4*s,Y],[hip[0],hip[1]],[X+4*s,Y]],1,col,w,seed,.5);line([hip,[h[0],h[1]+6*s]],1,col,w,seed+1,.4);
    line([[h[0]-8*s,h[1]+(a>0?0:15)*s],[h[0],h[1]+8*s],[h[0]+8*s,h[1]+(a>0?15:0)*s]],1,col,w,seed+2,.6);
    {const o=[];for(let i=0;i<=8;i++)o.push([h[0]+Math.cos(i*.785)*3.7*s,h[1]+Math.sin(i*.785)*4*s]);line(o,1,col,w,seed+3,.2)}}
  function spr(im,X,Y,rot,k,lift){const w=im.width*k,h=im.height*k;
    if(lift!=null){x.save();x.globalAlpha=.45;x.translate(Math.round(X+3+lift*26),Math.round(Y+4+lift*34));x.rotate(rot);x.drawImage(im.sh,-w/2,-h/2,w,h);x.restore()}
    x.save();x.translate(Math.round(X),Math.round(Y-(lift||0)*18));x.rotate(rot);x.drawImage(im,-w/2,-h/2,w,h);x.restore()}
  for(const k of ['mug','cap','pen']){const m=img[k],s=cv(m.width,m.height),y=s.getContext('2d');y.drawImage(m,0,0);y.globalCompositeOperation='source-in';y.fillStyle='#0a0408';y.fillRect(0,0,s.width,s.height);m.sh=s}
  const drops=[];{const r=rnd(77);for(let i=0;i<46;i++){const a=r()*6.283,v=60+r()*150;drops.push([Math.cos(a)*v,Math.sin(a)*v*.8,2+(r()*4|0),r()<.6?'#fff3d4':'#e8a21e'])}}
  const SM='#efe4cb';
  // t: seconds of building; h: seconds in the waiting loop (-1 = not yet); e: seconds in the finish (-1 = not yet)
  return function(t,h,e){
    const T=Math.floor(t*12)/12;boil=Math.floor((t+Math.max(h,0)+Math.max(e,0))*6)%3;
    const live=h>=0||e>=0,hh=Math.floor(Math.max(h,0)*12)/12,ee=e<0?-1:Math.floor(e*16)/16,beat=Math.floor(hh*2.5+(ee>0?ee*3:0)),f=(hh*2.5)%1;
    let sx=0,sy=0,bump=0;const slam=ee-.36;
    for(const s of S){const a=T-s.t-.17;if(a>=0&&a<.1&&!s.roll)sy=1}
    if(slam>=0){const k=Math.exp(-slam*7);sx=Math.round(Math.sin(slam*60)*6*k);sy=Math.round(Math.cos(slam*52)*6*k);bump=Math.round(8*Math.sin(Math.min(1,slam/.24)*Math.PI))}
    const nod=live&&ee<0&&f<.34?1:0;
    x.setTransform(1,0,0,1,0,0);x.drawImage(img.table,0,0);x.setTransform(1,0,0,1,sx,sy);x.drawImage(img.table,0,0);
    // the tape
    for(const s of S){const u=(T-s.t)/.17;if(u<=0)continue;let X=s.x-s.D/2,Y=s.y-s.D/2;
      if(s.roll){const k=Math.min(1,(T-.35)/.6);if(k<=0)continue;continue}
      if(u<1){const l=1-u*u;x.save();x.globalAlpha=1;x.translate(s.x+s.dx*l,s.y-90*l);x.rotate(l*.5*(s.dx>0?1:-1));const z=1+l*.35;x.drawImage(s.s,-s.D/2*z+30*l,-s.D/2*z+46*l,s.D*z,s.D*z);x.drawImage(s.c,-s.D/2*z,-s.D/2*z,s.D*z,s.D*z);x.restore();continue}
      const a=T-s.t-.17,q=a<.09?-2:0,j=bump*(s.y<330?(330-s.y)/200:0)|0;
      X=Math.round(X);Y=Math.round(Y)+q-j+(nod&&s.y<175&&s.y>90?1:0);
      x.drawImage(s.s,X+2+(j>>1),Y+3+j);x.drawImage(s.c,X,Y)}
    {const s=S[0],k=Math.min(1,Math.max(0,(T-.35)/.62));   // the roll lays the first strip
      if(k>0){const w=380*ease(k),L=s.x-190;x.save();x.beginPath();x.rect(L-4,s.y-20,w+(k>=1?12:0),40);x.clip();x.drawImage(s.s,Math.round(s.x-s.D/2)+2,Math.round(s.y-s.D/2)+3);x.drawImage(s.c,Math.round(s.x-s.D/2),Math.round(s.y-s.D/2));x.restore()}
      const out=Math.max(0,(T-.97)/.45);
      if(T>.05&&out<1){const X=Math.round(T<.35?-60+(s.x-190+60)*ease((T-.05)/.3):s.x-190+380*ease(k)+out*out*260),Y=s.y-22;
        x.fillStyle='rgba(10,4,8,.5)';x.fillRect(X-17,Y+8,46,44);
        const C=['#b8a676','#d9cc9f','#f3ead0','#fff8e2','#ede3c2','#d0c190','#a8946a','#86744f'];for(let i=0;i<8;i++){x.fillStyle=C[i];x.fillRect(X-22+i*5.5,Y,6,44)}
        x.fillStyle='rgba(110,80,40,.55)';for(let i=0;i<3;i++){const p=((X*.9+i*16)%44+44)%44;x.fillRect(X-22+p,Y,2,44)}
        x.fillStyle='#8a5a30';x.fillRect(X-9,Y-4,18,4);x.fillStyle='#5f3a1c';x.fillRect(X-9,Y+44,18,4)}}
    // light in the windows
    const W2=W.map((p,i)=>[p[0],p[1],i]);
    if(live)for(const p of W2){const on=ee>=.36||((beat+p[2])%4<2);if(!on)continue;x.fillStyle=ee>=.36?'#ffd83a':['#ffd21f','#ff7fb0','#7fd8ff','#b7f06a'][(p[2]+(beat>>2))%4];for(let i=0;i<34;i+=1){const w=(i*7+boil*3)%5;x.fillRect(p[0]+1+w%3,p[1]+i-(bump*.6|0),40-w%4,1)}}
    if(live)for(const p of W2)if(ee>=.36||(beat+p[2])%4<2)man(p[0]+21+(p[2]%2?-3:3),p[1]+33-(bump*.6|0),.95,beat+p[2],INK,2,p[2]*9+40);
    // the drawing
    let pen=null;x.save();x.translate(0,-(bump*.6|0));
    ST.forEach((s,i)=>{const k=(T+1/12-s.t)/s.d;if(k<=0)return;const p=line(s.pts,Math.min(1,k),s.col,s.w,i+1);if(k<1.6)pen=p});x.restore();
    // the bottle cap is the round window
    const ct=T-4.55;if(ct>0){let l=ct<.2?1-(ct/.2)**2:0,w=0;if(ct>=.2)w=Math.exp(-(ct-.2)*6)*Math.sin((ct-.2)*50)*.22;let r=ct*9*(ct<.2?1:0)+w,z=1+l*.8;
      if(slam>=0){l=Math.sin(Math.min(1,slam/.55)*Math.PI)*.9;r=slam*14*(slam<.55?1:0);z=1+l*.5}
      if(nod)l=.08;x.save();x.translate(320,132);const sq=slam>=0&&slam<.55?Math.abs(Math.cos(slam*22))*.85+.15:1;x.translate(-320,-132);
      const m=img.cap;x.save();x.globalAlpha=.45;x.translate(323+l*16,136+l*22);x.drawImage(m.sh,-m.width/2*z,-m.height/2*z,m.width*z,m.height*z);x.restore();
      x.save();x.translate(320,Math.round(132-l*30));x.rotate(r);x.scale(1,sq);x.drawImage(m,-m.width/2*z,-m.height/2*z,m.width*z,m.height*z);x.restore();x.restore()}
    // it comes alive: smoke, music, the two players
    const al=live?1:0;
    if(al){const tt=hh+(ee>0?ee:0);
      for(let i=0;i<3;i++){const u=((tt/2.4+i/3)%1),X=396+u*26+Math.sin(u*9+i)*7,Y=64-u*52,s=4+u*9;if(u<.9)line([[X-s,Y],[X-s*.2,Y-s*.8],[X+s,Y-s*.1],[X+s*.3,Y+s*.7],[X-s*.4,Y+s*.2],[X+s*.1,Y-s*.2]],1,SM,u<.6?3:2,i+60,1.4)}
      for(let i=0;i<4;i++){const u=((tt/2.4+i/4)%1),L=i%2?-1:1,X=320+L*(140+u*34+Math.sin(u*12)*5),Y=196-u*96,co=['#ff9ac0','#9be3ff','#ffe06a','#c6f58a'][i];if(u>.05&&u<.88){line([[X,Y],[X,Y-15],[X+8,Y-12]],1,co,2,i+80,.5);x.fillStyle=co;x.fillRect(Math.round(X)-5,Math.round(Y)-2,6,5)}}
      const jp=slam>=0?Math.round(16*Math.abs(Math.sin(slam*8))*Math.exp(-slam)):0;
      man(165,296-jp,2.1,slam>=0?0:beat,'#f0b52e',4,90);man(474,296-jp,2.1,slam>=0?0:beat+1,'#56c4f0',4,95)}
    // the pen: draws, then drums on the table
    if(T>.02||live){let X,Y,r=.62,l=0;
      if(pen){X=pen[0];Y=pen[1]-(bump*.6|0);l=.02}
      else if(T<3.7){const a=T;const b=a<.22?1-(a/.22)**2:Math.max(0,.16*Math.sin(Math.min(1,(a-.22)/.2)*Math.PI));X=505;Y=112;r=1.15-(a<.22?.4*(1-a/.22):0);l=b*1.2;X-=36;Y+=22}
      else if(!live&&T<5.2){const u=ease((T-4.96)/.24);X=398+u*92;Y=250+u*-78;l=.5*Math.sin(u*Math.PI)}
      else{X=490;Y=172;l=slam>=0?Math.max(0,.6*Math.sin(Math.min(1,slam/.3)*Math.PI)):(f<.25?0:.34);r=.62+(l>.1?.16:0)}
      if(T>=3.62&&T<3.76&&!pen){const u=(T-3.62)/.14;X=469+(302-469)*u;Y=134+(303-134)*u;l=.4;r=1.15-.5*u}
      const m=img.pen,w=m.width,H=m.height;
      x.save();x.globalAlpha=.4;x.translate(Math.round(X+4+l*22),Math.round(Y+4+l*28));x.rotate(-r);x.drawImage(m.sh,-w/2,0,w,H);x.restore();
      x.save();x.translate(Math.round(X),Math.round(Y-l*20));x.rotate(-r);x.drawImage(m,-w/2,0,w,H);x.restore()}
    // the finish: somebody puts a full glass down
    if(ee>=0){const m=img.mug,l=Math.max(0,1-(ee/.36))**.8,X=560,Y=78;
      if(slam<0){x.save();x.globalAlpha=.5*(1-l*.6);const z=1+l*.7;x.drawImage(m.sh,X+10+l*50-m.width/2*z,Y+12+l*60-m.height/2*z,m.width*z,m.height*z);x.restore();const g=1+l*2.6;x.globalAlpha=Math.min(1,(1-l)*2.2);x.drawImage(m,X+l*150-m.width/2*g,Y-l*120-m.height/2*g,m.width*g,m.height*g);x.globalAlpha=1}
      else{x.save();x.globalAlpha=.5;x.drawImage(m.sh,X+8-m.width/2,Y+9-m.height/2);x.restore();
        const k=1-Math.exp(-slam*7);for(const d of drops){x.fillStyle=d[3];const s=d[2];x.fillRect(Math.round(X-12+d[0]*k),Math.round(Y+d[1]*k-40*Math.sin(Math.min(1,slam/.35)*Math.PI)*(1-k*.5)),s,s)}
        const q=1+.12*Math.exp(-slam*12);x.drawImage(m,X-m.width/2*q,Y-m.height/2*q,m.width*q,m.height*q)}
      const wh=ease((ee-1.05)/.25);if(wh>0){x.setTransform(1,0,0,1,0,0);x.globalAlpha=wh;x.fillStyle='#ffdb99';x.fillRect(0,0,640,400);x.globalAlpha=1}}
    return c}}
