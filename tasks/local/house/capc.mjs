// node shot.mjs out_prefix "A:3.2:8" ... | page
import {spawn} from 'child_process';import fs from 'fs';import os from 'os';
const root=os.homedir()+'/Library/Caches/ms-playwright/chromium_headless_shell-1228/';
const find=d=>{for(const e of fs.readdirSync(d,{withFileTypes:true})){const p=d+'/'+e.name;if(e.isDirectory()){const r=find(p);if(r)return r}else if(/^(chrome-)?headless[-_]shell$/.test(e.name))return p}};
const port=9333,prof=process.cwd()+'/_prof';
const ch=spawn(find(root),['--remote-debugging-port='+port,'--user-data-dir='+prof,'--window-size=1360,950','--hide-scrollbars','file:///Users/deerman/Desktop/projects/game/docs/designs/house_loading.html'],{stdio:'ignore'});
const sl=ms=>new Promise(r=>setTimeout(r,ms));let ws,id=0;const wait={};const errs=[];
for(let i=0;i<50;i++){try{const l=await (await fetch(`http://127.0.0.1:${port}/json`)).json();const p=l.find(x=>x.type=='page');ws=new WebSocket(p.webSocketDebuggerUrl);await new Promise((r,j)=>{ws.onopen=r;ws.onerror=j});break}catch(e){await sl(200)}}
ws.onmessage=m=>{const d=JSON.parse(m.data);if(d.id)wait[d.id]?.(d);else if(d.method=='Runtime.exceptionThrown')errs.push(d.params.exceptionDetails.exception?.description||d.params.exceptionDetails.text)};
const cmd=(method,params={})=>new Promise(r=>{wait[++id]=r;ws.send(JSON.stringify({id,method,params}))});
const ev=async e=>{const r=await cmd('Runtime.evaluate',{expression:e,awaitPromise:true,returnByValue:true});return r.result.exceptionDetails?JSON.stringify(r.result.exceptionDetails.exception?.description):r.result.result.value};
await cmd('Runtime.enable');await sl(2500);

const F=[];for(let i=0;i<65;i++)F.push([i/12+.002,-1,-1]);for(let i=0;i<58;i++)F.push([5.4,i/12+.002,-1]);for(let i=0;i<22;i++)F.push([5.4,0,i/16+.002]);
await ev(`D.C.draw({t:0,h:-1,e:-1})`);await sl(300);
for(let i=0;i<F.length;i++){const [t,h,e]=F[i];
 const u=await ev(`(()=>{D.C.draw({t:${t},h:${h},e:${e}});return document.querySelector('#C canvas').toDataURL('image/png')})()`);
 fs.writeFileSync('C/'+String(i).padStart(3,'0')+'.png',Buffer.from(u.split(',')[1],'base64'))}
console.log(F.length,'errors',errs);ws.close();ch.kill();
