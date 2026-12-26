// node tools/ask/build-headings.mjs LIBRARY NEW_OUTPUT_DIR
// Only term keys and passage offsets are saved. Never copy the source corpus into Git.
import fs from 'node:fs';
import path from 'node:path';
import {inflateRawSync} from 'node:zlib';
import {key, words, plain} from '../../cloud/ask/shelf.mjs';
import {readyBook} from '../../cloud/ask/ready.mjs';
import { FOLK } from '../../cloud/ask/sayings.mjs';
const [root,dir,mode]=process.argv.slice(2);
const speakers=mode==='--voices';
if(!root||!dir||path.resolve(dir).startsWith(path.resolve(import.meta.dirname,'../..')+path.sep))throw Error('Choose a new directory outside the repository');
fs.mkdirSync(dir);
const read=f=>fs.readFileSync(path.join(root,'k',f));
const header=read('head.json').toString(),h=JSON.parse(header),letter=h.letters;
const index=new Map(), ignored=new Set(words('باب فصل مسألة كتاب مطلب فرع تتمة تنبيه فصل في من عن إلى هذا ما على حكم إذا الذي أن وما عند ولا وهو بها قال فيه قد ذلك لها في مسائل'));
const stats={version:1,edition:key(header),books:Object.keys(h.names).length,scanned:0,headings:0,dispute:0,parts:[]};
function decode(x) {
 let s='';
 for(let i=0;i<x.length;i++){
   const c=x[i];
   if(c===255){const n=x[++i];s+=x.toString('utf8',i+1,i+1+n);i+=n}
   else s+=c<128?String.fromCharCode(c):letter[c-128];
 }
 return s;
}
// Match attribution markers on packed bytes before decoding any body.
const encoded=s=>[...s].map(c=>c===' '?' ':String.fromCharCode(128+letter.indexOf(c))).join('');
const prefix=new RegExp('(?:'+['قال ','يقول ','قيل ل','أنشد ','قول '].map(encoded).join('|')+')');
const names=new Map();
for(const person of FOLK.slice(1))for(const name of person.keys){
 if(name.length<4||['الرسول','الامام','الحسن','علي','عمر','ابو بكر','الشيخ'].includes(name))continue;
 if(!names.has(name))names.set(name,person.name);
}
const phrase=new RegExp('(?:^|[\\\\s،:«])(?:و|ف)?(?:قال|يقول|قول|انشد|قيل ل) +(?!رسول)(?:(?:الامام|الشيخ|الحافظ|العلامه|القاضي|ابو الوفاء) +)?('+[...names.keys()].sort((a,b)=>b.length-a.length).join('|')+')(?=[^ء-ي]|$)','g');
const voices=new Set();
function speech(raw,at){
 const packed=raw.toString('latin1');
 if(!prefix.test(packed))return 0;
 const t=plain(decode(raw)).replace(/\b_/g,' ').replace(/ابن /g,'بن ').replace(/اب[يا] /g,'ابو ').replace(/\s+/g,' ');
 let n=0;
 for(const m of t.matchAll(phrase)){
   const speaker=names.get(m[1]),after=t.slice(m.index+m[0].length,m.index+m[0].length+260);
   const terms=[...new Set(words(after).filter(w=>w.length>=3&&!ignored.has(w)))];
   if(terms.length<3)continue;
   for(const term of terms){
     const k=key(speaker+'|'+term);
     let list=index.get(k);if(!list)index.set(k,list=[]);
     if(list.at(-1)!==at)list.push(at);
   }
   voices.add(speaker);n++;
 }
 return n;
}
for(const [part,p] of h.parts.entries()){
 let file=-1,fd,pos=0,book=0,prev='',count=0,seen=0;
 const lens=read(part+'/packs.bin');
 function slice(n){
  const data=Buffer.allocUnsafe(n);let done=0;
  while(done<n){
   const seq=Math.floor(pos/64000000);
   if(seq!==file){if(fd!==undefined)fs.closeSync(fd);fd=fs.openSync(path.join(root,'k',String(part),'pack.bin.'+seq),'r');file=seq}
   const got=fs.readSync(fd,data,done,n-done,pos%64000000);
   if(!got)throw Error('short pack');pos+=got;done+=got;
  }
  return data;
 }
 for(let i=0;i<lens.length;i+=4){
  const raw=inflateRawSync(slice(lens.readUInt32LE(i)));
  let off=0;
  for(let j=0;j<96&&seen<p.n;j++,seen++){
   const end=raw.indexOf(10,off),z=end<0?raw.length:end;
   if(z<=off)throw Error('missing passage '+part+'/'+seen);
   if(book+1<p.books.length&&seen>=p.books[book+1][2]){book++;prev=''}
   const b=p.books[book][0];
   let start=off;
   for(let t=0;t<3;t++)start=raw.indexOf(9,start)+1;
   const stop=raw.indexOf(9,start);
   if(!start||stop<start||stop>=z)throw Error('bad passage '+part+'/'+seen);
   off=z+1;
   if(readyBook(b)||/دار الإفتاء المصرية/.test(h.names[b][1]||''))continue;
   if(speakers){count+=speech(raw.subarray(stop+1,z),part*1e8+seen);continue}
   const encoded=raw.toString('latin1',start,stop);
   if(prev===encoded)continue;
   prev=encoded;
   const title=decode(raw.subarray(start,stop)).split(' » ').at(-1);
   const keys=new Set(words(title).filter(w=>w.length>=3&&!ignored.has(w)).map(key));
   if(!keys.size)continue;
   const split=/خلاف|اختلف|الاقوال|قولان|مذاهب/.test(plain(title));
   if(split)stats.dispute++;
   const at=part*1e8+seen+(split?0x80000000:0);
   for(const k of keys){
    let list=index.get(k);if(!list)index.set(k,list=[]);list.push(at);
   }
   count++;
  }
 }
 if(fd!==undefined)fs.closeSync(fd);
 if(seen!==p.n)throw Error('incomplete part');
 stats.scanned+=seen;stats.headings+=count;stats.parts.push({part,seen,count});
 console.log(part,seen,count,index.size);
}
const dict=new Uint32Array(3+index.size*3);dict.set([speakers?0x57415132:0x57415131,stats.edition,stats.headings]);
const out=fs.openSync(path.join(dir,'post.bin'),'wx');let offset=0,j=3;
for(const k of [...index.keys()].sort((a,b)=>a-b)){
 const list=index.get(k);dict.set([k,offset,list.length],j);j+=3;
 fs.writeFileSync(out,new Uint32Array(list));offset+=list.length;
}
fs.closeSync(out);
if(speakers){
 stats.voices=voices.size; stats.attributions=stats.headings;delete stats.headings;delete stats.dispute;
}
stats.terms=index.size;stats.postings=offset;
fs.writeFileSync(path.join(dir,'dict.bin'),dict);
fs.writeFileSync(path.join(dir,'manifest.json'),JSON.stringify(stats,null,2));
console.log(stats);
