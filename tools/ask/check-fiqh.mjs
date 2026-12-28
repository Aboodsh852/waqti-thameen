import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import {key} from '../../cloud/ask/shelf.mjs';
const [root,dir]=process.argv.slice(2);
const read=name=>fs.readFileSync(path.join(dir,name));
const stats=JSON.parse(read('manifest.json')),header=fs.readFileSync(path.join(root,'k/head.json'),'utf8');
const {parts}=JSON.parse(header);
const raw=read('dict.bin'),dict=new Uint32Array(raw.buffer,raw.byteOffset,raw.byteLength/4);
assert.equal(dict[0],0x46495131);
assert.equal(dict[1],key(header));assert.equal(dict[1],stats.edition);
assert.equal(dict[2],stats.passages);assert.equal(raw.length,(stats.terms+1)*12);
const fd=fs.openSync(path.join(dir,'post.bin'),'r');
assert.equal(fs.fstatSync(fd).size,stats.postings*8);
const buf=Buffer.alloc(12000*8);
let off=0;
for(let i=3;i<dict.length;i+=3){
 if(i>3)assert(dict[i-3]<dict[i]);
 const n=dict[i+2];assert(n>0&&n<=12000);assert.equal(off,dict[i+1]);
 assert.equal(fs.readSync(fd,buf,0,n*8,off*8),n*8);
 for(let j=0;j<n*8;j+=8){
   const at=buf.readUInt32LE(j),mask=buf.readUInt32LE(j+4),p=Math.floor(at/1e8),pos=at%1e8;
   assert(p<=1&&pos<parts[p].n&&(mask&255));
   assert(parts[p].shelves.some(([s,a,b])=>s===mask>>>16&&pos>=a&&pos<b));
 }
 off+=n;
}
fs.closeSync(fd);assert.equal(off,stats.postings);console.log({edition:stats.edition,terms:stats.terms,checked:off});
