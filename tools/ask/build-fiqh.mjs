// node tools/ask/build-fiqh.mjs LIBRARY NEW_OUTPUT_DIR
// Only term keys and passage offsets are saved. Never copy the source corpus into Git.
import fs from 'node:fs';
import path from 'node:path';
import {inflateRawSync} from 'node:zlib';
import {key, words, plain} from '../../cloud/ask/shelf.mjs';
import {readyBook} from '../../cloud/ask/ready.mjs';

const [root,dir,partition]=process.argv.slice(2);

if(!root||!dir||path.resolve(dir).startsWith(path.resolve(import.meta.dirname,'../..')+path.sep))throw Error('Choose a new directory outside the repository');
fs.mkdirSync(dir);
const read=f=>fs.readFileSync(path.join(root,'k',f));
const header=read('head.json').toString(),h=JSON.parse(header),letter=h.letters;
const index=new Map(), ignored=new Set(words('باب فصل مسألة كتاب مطلب فرع تتمة تنبيه فصل في من عن إلى هذا ما على حكم إذا الذي أن وما عند ولا وهو بها قال فيه قد ذلك لها في مسائل'));
const stats={partition:partition??"all",version:1,edition:key(header),books:Object.keys(h.names).length,scanned:0,parts:[]};
function decode(x) {
 let s='';
 for(let i=0;i<x.length;i++){
   const c=x[i];
   if(c===255){const n=x[++i];s+=x.toString('utf8',i+1,i+1+n);i+=n}
   else s+=c<128?String.fromCharCode(c):letter[c-128];
 }
 return s;
}
// Each posting is a source address and feature mask. No text or rulings are stored.
import {ready,excluded} from '../../cloud/ask/ready.mjs';
import {facets} from '../../cloud/ask/fiqh.mjs';
const volumes=new Set(),ban=new Set(),freq=new Map();
stats.features=Array(16).fill(0);
stats.passages=0;
for(const [b,n] of Object.entries(h.names))if(readyBook(+b)||excluded(n[0]+' '+n[1]))ban.add(+b);
for(const w of words('الذي التي يجوز عليه يكون وما حكم مسألة كان عند ولا إذا هذا هذه قال كما قوله ذلك عنه له على وجه بأن قبل بعد بين أبي ابن وهو الله تعالى مثل حتى فيه فقد ممن فإن وقد يعني ليس فلان الذين رسول إنما أيضا إلى باب من فصل قال كتاب دليل ذكر فقال لأنه أحد ولا به أنه ذلك وفي عند لأن عنه فإن أما'))ignored.add(w);
function record(b,shelf,at,head,text){
 if(ban.has(b)||/فتاوي|فتوي |الافتا.*المصري/.test(plain(head)))return;
 const t=plain(text).replace(/\s+/g,' ');
 const flags=facets(t);
 if(!(flags&255)||excluded(t)||ready({b,text}))return;
 const title=head.split(' » ').at(-1);
 const primary=new Set();
 function add(str,max){
   for(const w of words(str)){
     if(w.length<3||ignored.has(w))continue;
     primary.add(key(w));
     if(primary.size>=max)break;
   }
 }
 add(title,5);
 // Include topic words around the decisive clause, even in an unnamed chapter.
 const pivot=t.search(/يشترط|شرط |الا |اختلف|يجوز|يجب|يصح|لا يحل|وجب|اذا |حكم |بشرط|يلزم|جايز|يبطل|منع|يكره|يستحب|اتفق/);
 if(pivot>=0)add(t.slice(Math.max(0,pivot-45),pivot+110),11);
 if(primary.size<7)add(t.slice(0,185),8);
 if(!primary.size)return;
 const mask=flags|((shelf&31)<<16);
 for(const k of primary){
   let list=index.get(k);
   if(!list)index.set(k,list=new Uint32Array(4));
   const count=(freq.get(k)||0)+1;freq.set(k,count);
   if(count<=12000){
     if(count*2>list.length){
       const next=new Uint32Array(Math.min(24000,list.length*2));next.set(list);
       index.set(k,list=next);
     }
     list[count*2-2]=at;list[count*2-1]=mask;
   }
   else {
     // Deterministic reservoir for high-frequency terms across all shelves.
     let x=Math.imul(at^k,0x45d9f3b);x=Math.imul(x^(x>>>16),0x45d9f3b);
     const slot=((x^(x>>>16))>>>0)%count;
     if(slot<12000){list[slot*2]=at;list[slot*2+1]=mask}
   }
 }
 volumes.add(b);stats.passages++;
 for(let i=0;i<16;i++)if(flags&(1<<i))stats.features[i]++;
}


for(const [part,p] of h.parts.entries()){
 if(part>1)break;
 if(partition!=null&&part!==Number(partition))continue;
 let oldHead=null,heading="",file=-1,fd,pos=0,book=0,count=0,seen=0;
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
  if(i%8000===0)console.log({part,seen,postings:stats.passages});
  let off=0;
  for(let j=0;j<96&&seen<p.n;j++,seen++){
   const end=raw.indexOf(10,off),z=end<0?raw.length:end;
   if(z<=off)throw Error('missing passage '+part+'/'+seen);
   if(book+1<p.books.length&&seen>=p.books[book+1][2]){book++}
   const b=p.books[book][0];
   let start=off;
   for(let t=0;t<3;t++)start=raw.indexOf(9,start)+1;
   const stop=raw.indexOf(9,start);
   if(!start||stop<start||stop>=z)throw Error('bad passage '+part+'/'+seen);
   off=z+1;
   if(ban.has(b))continue;
   const encoded=raw.toString('latin1',start,stop);
   if(encoded!==oldHead){oldHead=encoded;heading=decode(raw.subarray(start,stop))}
   record(b,p.books[book][1],part*1e8+seen,heading,decode(raw.subarray(stop+1,z)));
   count++;
  }
 }
 if(fd!==undefined)fs.closeSync(fd);
 if(seen!==p.n)throw Error('incomplete part');
 stats.scanned+=seen;stats.parts.push({part,seen,count});
 console.log(part,seen,count,index.size);
}
const dict=new Uint32Array(3+index.size*3);dict.set([0x46495131,stats.edition,stats.passages]);
const out=fs.openSync(path.join(dir,'post.bin'),'wx');let offset=0,j=3;
for(const k of [...index.keys()].sort((a,b)=>a-b)){
 const list=index.get(k).subarray(0,2*Math.min(12000,freq.get(k)));dict.set([k,offset,list.length/2],j);j+=3;
 fs.writeFileSync(out,list);offset+=list.length/2;
}
fs.closeSync(out);
stats.booksIndexed=volumes.size; 
stats.terms=index.size;stats.postings=offset;
fs.writeFileSync(path.join(dir,'dict.bin'),dict);
fs.writeFileSync(path.join(dir,'manifest.json'),JSON.stringify(stats,null,2));
console.log(stats);
