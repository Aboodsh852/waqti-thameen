// node tools/ask/check-index.mjs LIBRARY HEADINGS VOICES
// Scan every key, range and address, including those that a small query suite never touches.
import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import {key} from '../../cloud/ask/shelf.mjs';
const [root,h,v]=process.argv.slice(2);
const read=(dir,file)=>fs.readFileSync(path.join(dir,file));
const json=(dir,file)=>JSON.parse(read(dir,file));
const header=read(root,'k/head.json').toString(),{parts,names}=JSON.parse(header);
for(const [dir,isVoice] of [[h,false],[v,true]]){
 const stats=json(dir,'manifest.json'),d=read(dir,'dict.bin'),p=read(dir,'post.bin');
 assert.equal(stats.version,1);
 assert.equal(stats.edition,key(header));
 assert.equal(stats.scanned,parts.reduce((s,t)=>s+t.n,0));
 assert.equal(d.length,12*(stats.terms+1));
 assert.equal(p.length,4*stats.postings);
 assert.equal(d.readUInt32LE(),isVoice?0x57415132:0x57415131);
 assert.equal(d.readUInt32LE(4),stats.edition);
 assert.equal(d.readUInt32LE(8),isVoice?stats.attributions:stats.headings);
 let prev=-1,next=0;
 for(let i=12;i<d.length;i+=12){
   const k=d.readUInt32LE(i),off=d.readUInt32LE(i+4),n=d.readUInt32LE(i+8);
   if(k<=prev||off!==next||!n||off+n>stats.postings)throw Error('invalid key at '+i);
   prev=k;next=off+n;
   let last=-1;
   for(let j=off;j<next;j++){
     const val=p.readUInt32LE(4*j),at=isVoice?val:val&0x7fffffff,part=Math.floor(at/1e8);
     if(!parts[part]||at%1e8>=parts[part].n||at<=last)throw Error('invalid passage at '+j);
     last=at;
   }
 }
 assert.equal(next,stats.postings);
 console.log(isVoice?'v40':'h40',stats.edition,stats.terms,next);
}
const {meta,people,books}=json(v,'aliases.json');
assert.equal(meta.edition,key(header));
assert.equal(meta.books,Object.keys(books).length);
assert.equal(meta.aliases,Object.keys(people).length);
for(const id of [...Object.keys(books),...Object.values(people)])assert(names[id]&&books[id]);
console.log('OpenITI',meta.books,meta.works,meta.aliases);
