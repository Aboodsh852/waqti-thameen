// Replay rejected historical evidence directly against the local library.
// No cloud binding, no text in the manifest or terminal.
import fs from 'node:fs';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {library} from '../../cloud/ask/study.mjs';
import {local} from './local.mjs';
import {candidate60,Allowance,assess60,result} from '../../cloud/ask/forty.mjs';
import {demands} from '../../cloud/ask/context.mjs';
const [, ,root,file]=process.argv;
if(!root||!file)throw Error('Expected LIBRARY regressions.json');
const {b}=library(local(root));
await b.open();
const cases=JSON.parse(fs.readFileSync(file,'utf8'));
assert(cases.length>0);
for(const {q,n,original:ref} of cases){
 const {segments}=ref;
 const rows=await b.raw(segments[0].at,segments.length);
 assert.equal(rows.length,segments.length);
 const quote=rows.map((x,j)=>{
   const s=segments[j];
   assert.equal(x.at,s.at);assert.equal(x.b,ref.book);assert.equal(x.p,s.p);
   assert.equal(x.head,rows[0].head);
   if(j)assert.equal(s.start,0);
   if(j+1<rows.length)assert.equal(s.end,x.text.length);
   return x.text.slice(s.start,s.end);
 }).join(' ');
 assert.equal(createHash('sha256').update(quote).digest('hex'),ref.sha256);
 const [title,author]=b.names[ref.book];
 const h={x:rows[0],title,author,unit:{start:rows[0],end:rows.at(-1),segments,quote,complete:true}};
 assert(!candidate60(q,h),'unsafe candidate '+n);
 const options={parts:demands(q),trace:{checks:[]}};
 const ledger=new Allowance({run(){throw Error('unexpected inference')}},undefined,60);
 const best=await assess60(q,[h],ledger,options,async()=>[h]);
 assert.equal(ledger.calls.length,0);
 const a=result(q,[h],best.ranked,best.verdict,options);
 assert(!a.lead&&a.level!=='sure');
 console.log({n,level:a.level,calls:ledger.calls.length});
}

