// Cross-walk OpenITI's metadata to local IDs. No text URLs fetched, no author attribution inferred.
import fs from 'node:fs';
import path from 'node:path';
import {plain,key} from '../../cloud/ask/shelf.mjs';
import {clean} from '../../cloud/ask/study.mjs';
const [root,tsv,out]=process.argv.slice(2);
const data=fs.readFileSync(path.join(root,'k','head.json'),'utf8'),h=JSON.parse(data);
const norm=t=>plain(t).replace(/[^ء-ي ]/g,' ').replace(/\s+/g,' ').trim().replace(/^كتاب /,'');
const rows=fs.readFileSync(tsv,'utf8').split(/\r?\n/);
if(!rows.shift().startsWith('version_uri\tdate\tauthor_ar'))throw Error('wrong dataset');
const lookup=new Map(),matches=new Map(),alias=new Map();
for(const [b,[title,author,d]] of Object.entries(h.names)){
 if(!author||!d)continue;
 const k=[norm(clean(title)),norm(author),d].join('|');
 if(!lookup.has(k))lookup.set(k,[]);
 lookup.get(k).push(+b);
}
let versions=0;
for(const line of rows){
 const [id,year,a,,t]=line.split('\t');
 if(!id||!a||!t||!+year||!/^[\w-]+\.[\w-]+\.[\w-]+$/.test(id))continue;
 const authors=[...new Set(a.split('::').map(norm))],titles=t.split('::').map(norm);
 const work=id.split('.').slice(0,2).join('.');
 for(const title of titles)for(const author of authors)for(const b of lookup.get([title,author,+year].join('|'))||[]){
   if(title.length<4||author.length<4)continue;
   versions++;
   if(!matches.has(b))matches.set(b,new Set());matches.get(b).add(work);
   for(const x of authors.filter(x=>x.length>5&&x.length<100&&x.includes(' '))){
     const k=key(x);
     if(!alias.has(k))alias.set(k,new Set());alias.get(k).add(b);
   }
 }
}
const books={},people={};
for(const [b,f] of matches)if(f.size===1)books[b]=key([...f][0]);
for(const [k,bs] of alias){
 const ids=[...bs].filter(b=>books[b]);
 if(ids.length&&new Set(ids.map(b=>h.names[b][1])).size===1)people[k]=ids[0];
}
const meta={edition:key(data),source:'https://github.com/OpenITI/kitab-metadata-automation',rows:rows.filter(Boolean).length,books:Object.keys(books).length,works:new Set(Object.values(books)).size,aliases:Object.keys(people).length};
fs.writeFileSync(out,JSON.stringify({meta,books,people}),{flag:'wx'});console.log(meta);
