import {spawn} from 'node:child_process';
import {createInterface} from 'node:readline';
import path from 'node:path';
import fs from 'node:fs';
import {fileURLToPath} from 'node:url';
import {excluded,ready} from '../../cloud/ask/ready.mjs';
import {tokens} from '../../cloud/ask/sayings.mjs';

export async function lexicalLocations(B,query){
  const terms=[...new Set(tokens(query).filter(w=>w.length>=3))];
  const df=await B.counts(terms);
  const ids=terms.map((w,i)=>[w,df[i]]).filter(([,n])=>n>0&&n<180000)
    .sort((a,b)=>a[1]-b[1]).slice(0,6).map(x=>x[0]);
  if(ids.length<2)return [];
  const ways=[ids.slice(0,4).map(w=>[w])];
  for(let i=0;i<ids.length;i++){
    const group=ids.filter((_,j)=>j!==i).slice(0,3);
    if(group.length>=2)ways.push(group.map(w=>[w]));
  }
  const found=await B.look(ways,()=>6);
  return [...new Set([...found.values()].flat().sort((a,b)=>b[1]-a[1]).map(x=>x[0]))].slice(0,36);
}

export async function readingWindows(B,query,locations){
  const terms=new Set(tokens(query).filter(w=>w.length>=3).map(w=>w.replace(/^[وفب]?ال(?=.{3})/,'')));
  const pages=[];
  for(const x of await B.read([...new Set(locations)])){
    const info=B.about(x.b);
    if(ready(x)||excluded(info.title+' '+info.author+' '+x.text))continue;
    const parts=x.text.split(/\s+/);
    let at=0,high=-1;
    for(let i=0;i<parts.length;i+=15){
      const window=parts.slice(i,i+32).join(' ');
      const matched=new Set(tokens(window).map(w=>w.replace(/^[وفب]?ال(?=.{3})/,'')).filter(w=>terms.has(w)));
      if(matched.size>high){high=matched.size;at=i;}
    }
    const excerpt=parts.slice(at,at+32).join(' ');
    if(excerpt)pages.push({text:(at?'… ':'')+excerpt+(at+32<parts.length?' …':''),at:x.at,b:x.b,p:x.p,title:info.title});
  }
  return pages;
}

export async function librarySearch(root,B,query){
  await B.open();
  const meta=JSON.parse(fs.readFileSync(path.join(root,'library','manifest.json'),'utf8'));
  if(B.edition!==meta.edition)throw Error('Library version mismatch');
  const file=fileURLToPath(new URL('./library_search.py',import.meta.url));
  const child=spawn(process.env.WAQTI_PYTHON||'python3',[file,root,query],{windowsHide:true,stdio:['pipe','pipe','inherit']});
  const done=new Promise(resolve=>{
    child.once('error',()=>resolve(-1));child.once('close',resolve);
  });
  const lines=createInterface({input:child.stdout})[Symbol.asyncIterator]();
  try{
    const locations=JSON.parse((await lines.next()).value);
    const pages=await readingWindows(B,query,[...await lexicalLocations(B,query),...locations]);
    child.stdin.end(JSON.stringify(pages.map(x=>x.text))+'\n','utf8');
    const order=JSON.parse((await lines.next()).value);
    if(await done!==0)throw Error('Local ranker failed');
    return {status:'مقاطع مقترحة للقراءة من المكتبة. تشابه الموضوع لا يثبت نسبة القول.',candidates:order.slice(0,5).map(i=>({...pages[i],evidence:[]}))};
  }finally{
    if(child.exitCode===null)child.kill();
  }
}
