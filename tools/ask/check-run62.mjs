// Offline. Validate an entire fixed question set, including unanswered rows.
import fs from 'node:fs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
const [, ,questions,run,digest]=process.argv;
if(!questions||!run||!digest)throw Error('Expected cases.json run.ndjson SHA256');
const raw=fs.readFileSync(questions);
assert.equal(createHash('sha256').update(raw).digest('hex'),digest.toLowerCase());
const cases=JSON.parse(raw);
assert(cases.length>0);
assert.equal(new Set(cases.map(([q])=>q.trim())).size,cases.length);
const seen=new Set(),done=new Set(),states={},levels={};
let total=0,maximum=0,peak=0,unknown=0,accepted=0,requests=0;
for(const line of fs.readFileSync(run,'utf8').trim().split(/\r?\n/)){
 const row=JSON.parse(line),i=row.i;
 assert(Number.isSafeInteger(i)&&i>=0&&i<cases.length);
 if(row.start){assert(!seen.has(i));seen.add(i);continue}
 assert(seen.has(i)&&!done.has(i));done.add(i);
 assert.equal(row.q,cases[i][0]);
 let cost=0;
 for(const c of row.calls){
   requests++;
   assert(Number.isSafeInteger(c.reservation)&&c.reservation>0&&!c.over);
   peak=Math.max(peak,cost+c.reservation);assert(peak<=60000000);
   if(c.unknown){assert(c.actual==null);unknown++;cost+=c.reservation;continue}
   assert(Number.isSafeInteger(c.n)&&c.n>0&&Number.isSafeInteger(c.w)&&c.w>=0);
   assert(['gemma','flash'].includes(c.name));
   const expected=c.name==='gemma'?9091*c.n+27273*c.w:3455*c.n;
   assert.equal(c.actual,expected);
   assert(c.actual<=c.reservation);
   cost+=c.actual;
 }
 assert.equal(cost,row.used);total+=cost;maximum=Math.max(maximum,cost);
 const level=row.kind||row.level;levels[level]=(levels[level]||0)+1;
 for(const c of row.checks||[])states[c.state]=(states[c.state]||0)+1;
 if(!row.evidence)continue;
 assert.equal(row.level,'sure');
 const {indices,ranges,confirmation,segments}=row.evidence;
 assert(indices.length>0&&indices.length===ranges.length&&segments.length>0);
 assert(indices.every(i=>Number.isInteger(i)&&i>=1&&i<=9));
 assert(ranges.every(r=>Number.isSafeInteger(r.start)&&r.start>=0&&Number.isSafeInteger(r.end)&&r.end>r.start));
 assert(confirmation===undefined||(Number.isFinite(confirmation)&&confirmation>=.88&&confirmation<=1));
 assert(row.checks.some(c=>c.state==='full'&&(c.support??c.rank)>=.88));
 accepted++;
}
assert.equal(done.size,cases.length);
console.log(JSON.stringify({n:done.size,accepted,levels,states,requests,unknown,total:total/1e6,mean:total/done.size/1e6,maximum:maximum/1e6,peak:peak/1e6},null,2));
