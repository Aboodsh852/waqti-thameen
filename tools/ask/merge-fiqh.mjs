// Merge the two disjoint legal collections. Proportional sampling for common stems.
import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
const [first,second,out]=process.argv.slice(2);
if(!out||path.resolve(out).startsWith(path.resolve(import.meta.dirname,'../..')+path.sep))throw Error('Select a new directory outside the repository');
const input=[first,second].map((dir,p)=>{
 const get=n=>fs.readFileSync(path.join(dir,n));
 const stats=JSON.parse(get('manifest.json'));
 const d=get('dict.bin'),post=get('post.bin');
 const dict=new Uint32Array(d.buffer,d.byteOffset,d.byteLength/4);
 assert.equal(stats.partition,String(p));assert.equal(stats.parts.length,1);
 assert.equal(stats.parts[0].part,p);assert.equal(dict[0],0x46495131);
 assert.equal(dict[1],stats.edition);assert.equal(dict[2],stats.passages);
 assert.equal(dict.length,3+3*stats.terms);assert.equal(post.length,8*stats.postings);
 return {dict,post,stats,i:3};
});
const [a,b]=input.map(x=>x.stats);assert.equal(a.edition,b.edition);
const stats={version:1,edition:a.edition,books:a.books,scanned:a.scanned+b.scanned,passages:a.passages+b.passages,
 booksIndexed:a.booksIndexed+b.booksIndexed,parts:[...a.parts,...b.parts],features:a.features.map((v,i)=>v+b.features[i]),terms:0,postings:0};
fs.mkdirSync(out);
const dict=new Uint32Array(3+3*(a.terms+b.terms));dict.set([0x46495131,a.edition,stats.passages]);
const fd=fs.openSync(path.join(out,'post.bin'),'wx');
const scratch=Buffer.alloc(12000*8);
while(true){
 const k=Math.min(...input.map(s=>s.dict[s.i]??Infinity));
 if(!Number.isFinite(k))break;
 const sources=input.filter(s=>s.dict[s.i]===k);
 const total=sources.reduce((n,s)=>n+s.dict[s.i+2],0);
 const count=Math.min(12000,total);
 dict.set([k,stats.postings,count],3+stats.terms*3);
 let written=0;
 for(const s of sources){
   const n=s.dict[s.i+2],offset=s.dict[s.i+1]*8;
   const take=total<=count?n:s===sources.at(-1)?count-written:Math.round(n*count/total);
   if(take===n)s.post.copy(scratch,written*8,offset,offset+n*8);
   else for(let j=0;j<take;j++){
     const pos=offset+8*Math.floor(j*n/take);
     scratch.writeBigUInt64LE(s.post.readBigUInt64LE(pos),8*(written+j));
   }
   written+=take;s.i+=3;
 }
 assert.equal(written,count);fs.writeFileSync(fd,scratch.subarray(0,count*8));
 stats.postings+=count;stats.terms++;
}
fs.closeSync(fd);
fs.writeFileSync(path.join(out,'dict.bin'),dict.subarray(0,3+3*stats.terms));
fs.writeFileSync(path.join(out,'manifest.json'),JSON.stringify(stats,null,2));
console.log(stats);
