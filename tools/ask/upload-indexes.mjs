// node tools/ask/upload-indexes.mjs [--go] [--only v40,quote-links.bin,h40,f43] [--offline]
// Sends the four search indexes to the library's bucket, one file at a time, and reads each back to compare it byte by byte.
// Without --go nothing is sent: the files here are checked, and the bucket is only asked what it holds (--offline: not even that).
// It deploys nothing and turns nothing on: a setting in cloud/ask/wrangler.jsonc does that, by hand, afterwards.
import fs from 'node:fs';
import path from 'node:path';
import {homedir} from 'node:os';
import {createHash} from 'node:crypto';
import {spawn,spawnSync} from 'node:child_process';
import {key} from '../../cloud/ask/shelf.mjs';

const BUCKET='waqti-library',EDITION=3174243004,LIMIT=300*1024*1024; // wrangler sends no larger file
const FROM=process.env.WAQTI_INDEXES||path.join(homedir(),'Documents/Codex/2026-12-26/new-chat');
// Name in the bucket, file here, bytes, sha256. The words come after their lists: a reader opens dict.bin first.
const FILES=[
 ['v40/post.bin','outputs/voices1/post.bin',8769300,'57985aa71e99c2c56e18ca522ef3ff01f26966fdc02bc1603a58f5bfdad4ae8c'],
 ['v40/aliases.json','outputs/voices1/aliases.json',34788,'7c55a2f8410ec44a55d88c26ce60402e19024d9e985f4ce7ecb3fc56be0586e3'],
 ['v40/dict.bin','outputs/voices1/dict.bin',5610876,'69d38e4b9618610e0cb0f88faec412095e500314108045292f2137ad59ded20c'],
 ['quote-links.bin','outputs/quote-links.bin',127323732,'f3f24876a1b5b414797cb43713bcb85a3dd89eb3bf4136fb2a09f1688195b030'],
 ['h40/post.bin','outputs/headers1/post.bin',38843276,'ab89d70f196065caac711e44071688adcd70b08f610b501fa5c3fd82c8fa9d6f'],
 ['h40/dict.bin','outputs/headers1/dict.bin',1323060,'73de029ef1b0c831f18d01ce445cf9dfef179f73b2fc4eb12f5bc5147f4016fb'],
 ['f43/post.bin','work/release43/f43/post.bin',187099952,'401ded0166efeb266ea232ffa444293cc8349423b54241975833d66669623d60'],
 ['f43/dict.bin','work/release43/f43/dict.bin',1953912,'e20bde8aa2028b5ff1f226107517e07cc99b743ab33be8f0d8f7eb13d261c5e9']
];
const args=process.argv.slice(2),go=args.includes('--go'),offline=args.includes('--offline')&&!go;
const only=args.includes('--only')?(args[args.indexOf('--only')+1]||'').split(',').filter(Boolean):null;
const odd=args.filter((a,i)=>!['--go','--dry','--offline','--only'].includes(a)&&args[i-1]!=='--only');
if(odd.length||only&&(!only.length||only.some(o=>!FILES.some(([n])=>n===o||n.startsWith(o+'/')))))throw Error('Unknown option '+[...odd,...(only||[])].join(' '));
const list=FILES.filter(([n])=>!only||only.some(o=>n===o||n.startsWith(o+'/')));
const mb=n=>(n/1e6).toFixed(1)+' MB',wait=ms=>new Promise(y=>setTimeout(y,ms));

const sha=file=>new Promise((yes,no)=>{const h=createHash('sha256');fs.createReadStream(file).on('data',d=>h.update(d)).on('end',()=>yes(h.digest('hex'))).on('error',no)});
// One line for the shell; every name in it is written above, none comes from outside.
const wrangler=line=>spawn('npx wrangler r2 object '+line,{shell:true,windowsHide:true,stdio:['ignore','pipe','pipe'],env:{...process.env,CI:'true',WRANGLER_SEND_METRICS:'false'}});
const stop=p=>process.platform==='win32'?spawnSync('taskkill',['/pid',String(p.pid),'/t','/f'],{windowsHide:true}):p.kill();
const said=t=>t.replace(/\x1b\[[0-9;]*m/g,'').replace(/[0-9a-f]{32}/g,'<id>').split('\n').find(l=>/error/i.test(l))?.trim().slice(0,160)||'no answer';

/** wrangler can neither list nor ask for a size: the object itself is read back and compared with the file here, never kept.
 * most: stop after so many bytes. → 'missing', 'same', 'begins the same', 'different' or 'unknown: …' */
const look=(name,file,most=Infinity)=>new Promise(done=>{
 const p=wrangler(`get "${BUCKET}/${name}" --remote --pipe`),fd=fs.openSync(file,'r'),size=fs.fstatSync(fd).size;
 let at=0,bad=false,err='',over=false;
 const end=state=>{if(over)return;over=true;clearTimeout(timer);fs.closeSync(fd);done(state)};
 const timer=setTimeout(()=>{end('unknown: too slow');stop(p)},30*60000);
 p.stderr.on('data',d=>err+=d);
 p.stdout.on('data',d=>{
  if(over)return;
  const b=Buffer.alloc(d.length),n=at<size?fs.readSync(fd,b,0,d.length,at):0;
  if(n!==d.length||!b.equals(d))bad=true;
  at+=d.length;
  // a missing object leaves an empty line here and its reason beside it, so a few bytes prove nothing
  if(at>4096&&(bad||at>=most&&at<size)){end(bad?'different':'begins the same');stop(p)}
 });
 p.on('error',e=>end('unknown: '+e.message));
 p.on('close',code=>end(/key does not exist/.test(err)?'missing':code?'unknown: '+said(err):!bad&&at===size?'same':'different'));
});
const put=(name,file)=>new Promise(done=>{
 const p=wrangler(`put "${BUCKET}/${name}" --remote --content-type application/octet-stream --file "${file}"`);let t='';
 p.stdout.on('data',d=>t+=d);p.stderr.on('data',d=>t+=d);
 p.on('error',e=>done(e.message));p.on('close',code=>done(code?said(t):''));
});
/** the edition of the library that is in the bucket now: an index of another edition would be passed over by the server */
const edition=()=>new Promise(done=>{
 const p=wrangler(`get "${BUCKET}/k/head.json" --remote --pipe`),L=[];let err='';
 p.stdout.on('data',d=>L.push(d));p.stderr.on('data',d=>err+=d);
 p.on('error',e=>done(e.message));p.on('close',code=>done(code?said(err):key(Buffer.concat(L).toString())));
});

// 1. the files here: all of them must be right before the first is sent
let wrong=0;
for(const [name,from,bytes,sum] of list){
 const file=path.join(FROM,from),size=fs.existsSync(file)?fs.statSync(file).size:-1;
 const state=size<0?'NOT HERE '+file:size!==bytes?'WRONG SIZE '+size:size>LIMIT?'TOO BIG for one upload':await sha(file)!==sum?'WRONG CONTENT':'ok';
 if(state!=='ok')wrong++;
 console.log(name.padEnd(17),String(bytes).padStart(10),sum,state);
}
console.log(list.length+' files, '+mb(list.reduce((n,f)=>n+f[2],0))+(wrong?', '+wrong+' not as they should be. Nothing was sent.':', all as they were checked'));
if(wrong)process.exit(1);
if(offline){console.log('The bucket was not asked. Nothing was sent.');process.exit(0)}

// 2. the bucket
const now=await edition();
if(now!==EDITION){console.log('The library in the bucket is not edition '+EDITION+': '+now+'. Nothing was sent.');process.exit(1)}
console.log('The library in '+BUCKET+' is edition '+EDITION+', as these indexes need');
const out=[];
for(const [name,from,bytes] of list){
 const file=path.join(FROM,from);let state=await look(name,file,go?Infinity:1<<20);
 if(!go){
  out.push([name,bytes,state]);
  console.log(name.padEnd(17),state==='missing'?'not there yet':state==='different'?'there, but DIFFERENT':state==='same'||state==='begins the same'?'there already ('+state+')':state);
  continue;
 }
 if(state==='same'){console.log(name.padEnd(17),'already there, the same');out.push([name,bytes,'kept']);continue}
 // 3. one at a time; what was sent is read back whole before the next one begins
 for(let t=1;t<=4&&state!=='same';t++){
  if(t>1)await wait(5000*3**(t-2));
  const t0=Date.now();console.log(name.padEnd(17),'sending '+mb(bytes)+(t>1?', try '+t:''));
  const failed=await put(name,file);
  if(failed){console.log(name.padEnd(17),'failed: '+failed);state=failed;continue}
  const sent=(Date.now()-t0)/1000;state=await look(name,file);
  console.log(name.padEnd(17),state==='same'?'sent in '+Math.round(sent)+' s and read back: the same':'read back: '+state);
 }
 out.push([name,bytes,state==='same'?'sent':'FAILED '+state]);
 if(state!=='same')break; // a line that is down will not carry the next one either: run it again, what is there is passed over
}

// 4. what was done
if(!go){
 const need=out.filter(x=>['missing','different'].includes(x[2])),lost=out.filter(x=>x[2].startsWith('unknown'));
 console.log(`\nDRY RUN, nothing was sent. To send: ${need.length} files, ${mb(need.reduce((n,x)=>n+x[1],0))}. There already: ${out.length-need.length-lost.length}. Not known: ${lost.length}.`);
 console.log('To send them: node tools/ask/upload-indexes.mjs --go'+(only?' --only '+only.join(','):''));
}else{
 const sent=out.filter(x=>x[2]==='sent'),bad=out.filter(x=>x[2].startsWith('FAILED'));
 console.log(`\nSent ${sent.length} files, ${mb(sent.reduce((n,x)=>n+x[1],0))}. Already there: ${out.filter(x=>x[2]==='kept').length}. Failed: ${bad.length}. Not tried: ${list.length-out.length}.`);
 console.log(bad.length||list.length>out.length?'Run the same line again: what is there is passed over.':'Every file was read back and is the same. Nothing is turned on yet.');
 process.exitCode=bad.length||list.length>out.length?1:0;
}
