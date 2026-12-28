// Local only. The fixture contains new questions and lexical cues, not verdicts.
import fs from 'node:fs';
import assert from 'node:assert/strict';
import {local} from './local.mjs';
import {findBooks} from '../../cloud/ask/finder.mjs';
import {scopeMatch} from '../../cloud/ask/fiqh.mjs';
import {plain} from '../../cloud/ask/shelf.mjs';
import {library} from '../../cloud/ask/study.mjs';
const [root,heads,index,fixture,output]=process.argv.slice(2);
const base=local(root,heads,null,index);
const B=library(base).b;await B.open();
const env={...base,FIQH_INDEX:'1',INDEX_EDITION:String(B.edition)};
const questions=JSON.parse(fs.readFileSync(fixture,'utf8'));
const result=[];
for(const [q,cues] of questions){
 const analyze=async e=>{
   const trace={},start=Date.now();
   const hits=await findBooks(e,q,{trace});
   const ms=Date.now()-start;
   assert(!trace.fiqhError&&!trace.headError);
   for(const {unit,x} of hits){
     const seg=unit.segments,rows=await B.raw(seg[0].at,seg.length);
     assert.equal(rows.length,seg.length);
     const quote=rows.map((r,j)=>{
       const s=seg[j];assert.equal(r.b,x.b);assert.equal(r.p,s.p);
       assert.equal(r.at,s.at);assert.equal(r.head,x.head);
       if(j)assert.equal(s.start,0);
       if(j+1<seg.length)assert.equal(s.end,r.text.length);
       return r.text.slice(s.start,s.end);
     }).join(' ');
     assert.equal(unit.quote,quote);
   }
   const rank=1+hits.findIndex(({unit:{quote}})=>scopeMatch(q,quote)&&cues.split(' ').every(c=>c.split('|').some(w=>plain(quote).includes(plain(w)))));
   return {ms,rank,count:hits.length,linked:trace.fiqh||0};
 };
 const before=await analyze(base),after=await analyze(env);
 result.push({q,cues,before,after});
}
fs.writeFileSync(output,JSON.stringify(result,null,2),{flag:'wx'});
