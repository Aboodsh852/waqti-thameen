import fs from 'node:fs';
import path from 'node:path';
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {local} from './local.mjs';
import {library} from '../../cloud/ask/study.mjs';
import {tokens,one,quoteLinks} from '../../cloud/ask/sayings.mjs';

// Given local candidate readings, collect pointers only. No hashed match is
// evidence. The interactive reader checks the actual text and both signatures.
const [folder,lib,links]=process.argv.slice(2);
if(!folder||!lib)throw Error('Expected INDEX LIBRARY [LINKS_FOLDER]');
const root=fs.realpathSync(folder);
const rel=path.relative(fs.realpathSync(fileURLToPath(new URL('../../',import.meta.url))),root);
if(!rel||(!path.isAbsolute(rel)&&rel!=='..'&&!rel.startsWith('..'+path.sep)))throw Error('External folder required');
const rows=JSON.parse(fs.readFileSync(path.join(root,'sayings.json'),'utf8'));
const filename=path.join(root,'locations.json');
if(fs.existsSync(filename))throw Error('Use a new output directory');
const B=library(local(lib)).b;
await B.open();
const source=path.resolve(lib,'k');
const head=JSON.parse(fs.readFileSync(path.join(source,'head.json'),'utf8'));
if(head.parts.length!==8||head.letters.length>127)throw Error('Unexpected library');
const vectors=path.join(root,'library');
const project=fs.existsSync(path.join(vectors,'projection.bin'));
const gaps=Object.create(null);
const phrases=rows.map(r=>tokens(r.t));
if(phrases.some(q=>q.length<3||q.length>64))throw Error('Expected 3 to 64 tokens per reading');
const masked=phrases.map((q,i)=>{
  if(q.length<8)return q;
  const line=q.slice();
  line.splice(4,Math.min(1+i%3,q.length-7),'*');
  return line;
});
const fingerprint=r=>r.at+'|'+tokens(r.t).map(one).join(' ');
const scratch=fs.mkdtempSync(path.join(root,'pointers-'));
const input=path.join(scratch,'input.txt'),output=path.join(scratch,'output.txt');
try{
  const header=[
    head.letters.map(c=>c.charCodeAt(0)).join(' '),
    ...head.parts.map(p=>[p.n,...p.books.map(b=>b[2])].join(' ')),
    ...phrases.concat(masked).map(q=>q.join(' '))
  ];
  fs.writeFileSync(input,header.join('\n'),{flag:'wx'});
  const java=fileURLToPath(new URL('./SemanticLocations.java',import.meta.url));
  execFileSync('java',['-Dfile.encoding=UTF-8','-XX:ActiveProcessorCount=1','-Xmx128m',java,source,input,output,...(project?[vectors]:[])],
    {windowsHide:true,stdio:'inherit'});
  const refs=Object.create(null);
  const store=links?local(links).SHELVES:null;
  for(const row of rows){
    const keys=store?await quoteLinks(store,B.edition,row.t):[];
    refs[fingerprint(row)]=keys;
  }
  for(const line of fs.readFileSync(output,'utf8').split(/\r?\n/)){
    if(!line)continue;
    const [i,at]=line.split(' ').map(Number);
    if(i>=rows.length){
      const pattern=masked[i-rows.length].join(' ');
      if(pattern.includes(' * ')){
        const hits=gaps[pattern]??=[];
        if(!hits.includes(at))hits.push(at);
      }
      continue;
    }
    const ids=refs[fingerprint(rows[i])];
    if(!ids.includes(at))ids.push(at);
  }
  if(project){
    const parts=head.parts.map(p=>p.n);
    for(let i=0;i<parts.length;i++)for(const [ext,size] of [['vectors',64],['signs',8]]){
      if(fs.statSync(path.join(vectors,i+'.'+ext)).size!==size*parts[i])throw Error('Incomplete vector file');
    }
    fs.writeFileSync(path.join(vectors,'manifest.json'),JSON.stringify({edition:B.edition,parts,books:B.count,dimensions:64}),{flag:'wx'});
  }
  fs.writeFileSync(path.join(root,'gaps.json'),JSON.stringify({edition:B.edition,refs:gaps}),{flag:'wx'});
  fs.writeFileSync(filename,JSON.stringify({edition:B.edition,refs}),{flag:'wx'});
}finally{
  for(const f of [input,output])if(fs.existsSync(f))fs.unlinkSync(f);
  fs.rmdirSync(scratch);
}
