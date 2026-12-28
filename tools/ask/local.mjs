import fs from 'node:fs';
import path from 'node:path';
import {findBooks} from '../../cloud/ask/finder.mjs';
import {pathToFileURL} from 'node:url';

export function local(root,headers,voices,fiqh){
  const name=n=>fiqh&&n.startsWith('f43/')?path.join(fiqh,n.slice(4)):n.startsWith('h40/')?path.join(headers,n.slice(4)):n.startsWith('v40/')?path.join(voices,n.slice(4)):path.join(root,n);
  const store={
    async get(n){const b=fs.readFileSync(name(n));return b.buffer.slice(b.byteOffset,b.byteOffset+b.length)},
    async range(n,offset,length){
      const fd=fs.openSync(name(n),'r'),u=new Uint8Array(length);
      try{if(fs.readSync(fd,u,0,length,offset)!==length)throw Error('short read');return u.buffer}
      finally{fs.closeSync(fd)}
    }
  };
  return {SHELVES:store,FIQH_STORE:fiqh?store:null,HEAD_STORE:headers?store:null,VOICE_STORE:voices?store:null};
}
if (process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url) {
  const [, , root,headers,q,voices]=process.argv;
  if(!root||!headers||!q)throw Error('Expected LIBRARY HEADINGS "query" [VOICES]');
  if(voices){
    const {answer}=await import('../../cloud/ask/worker.mjs');
    const a=await answer({...local(root,headers,voices),FORTY:'1'},{mode:'ask',q,scope:{}},()=>{});
    const ids=[a.from,...(a.points||[]).flatMap(p=>p.cites||[])].filter(Boolean).map(c=>[c.b,c.p,c.title]);
    console.log({kind:a.kind,level:a.level,ids,neurons:a.cost.house||0});
  } else {
  const trace={},hits=await findBooks(local(root,headers),q,{trace});
  console.log(trace,hits.map(h=>[h.x.b,h.x.p,h.unit.complete,h.unit.quote.length,h.title.slice(0,33)]));
}
}
