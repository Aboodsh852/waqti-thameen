// node tools/ask/build-quote-links.mjs LIBRARY NEW_OUTPUT_DIR
// JDK 17+ with source-file support. The generated file contains pointers only.
// Enable QUOTE_LINKS=1 only with the matching quote-links.bin in SHELVES.
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import {fileURLToPath} from 'node:url';
import {execFileSync} from 'node:child_process';
import {FOLK,tokens} from '../../cloud/ask/sayings.mjs';
import {key} from '../../cloud/ask/shelf.mjs';

const [root,dir,mode]=process.argv.slice(2);
const triples=mode==='--trigrams';
if(mode&&!triples)throw Error('Unknown indexing mode');
if(!root||!dir)throw Error('Expected LIBRARY NEW_OUTPUT_DIR');
const source=path.resolve(root,'k');
const raw=fs.readFileSync(path.join(source,'head.json'),'utf8'),h=JSON.parse(raw);
if(h.parts.length!==8 || h.letters.length>127)throw Error('Unexpected library layout');
const aliases=new Set(FOLK.flatMap(x=>x.keys).flatMap(k=>[
  k,k.replace(/(^| )بن /g,'$1ابن '),k.replace(/ابو /g,'ابي '),k.replace(/ابو /g,'ابا ')
]));
const verbs=tokens('قال فقال وقال قالت وقالت قول بقول كقول لقول يقول ويقول انشد وانشد سمعت كلام كتب وكتب روي وروي');
const header=[
  h.letters.map(c=>c.charCodeAt(0)).join(' '),
  ...h.parts.map(p=>[p.n,...p.books.map(x=>x[2])].join(' ')),
  verbs.join(' '),...aliases
].join('\n');
fs.mkdirSync(dir,{recursive:true});
const dest=path.resolve(dir,triples?'quote-triples.bin':'quote-links.bin');
if(fs.existsSync(dest))throw Error('Choose a fresh output directory');
const scratch=fs.mkdtempSync(path.join(os.tmpdir(),'waqti-quote-links-'));
const metadata=path.join(scratch,'header.txt');
try{
  fs.writeFileSync(metadata,header);
  const code=fileURLToPath(new URL('./QuoteLinks.java',import.meta.url));
  execFileSync('java',['-Dfile.encoding=UTF-8','-Xmx680m','-XX:+UseSerialGC','-XX:ActiveProcessorCount=1',code,source,metadata,dest,String(key(raw)),...(triples?[mode]:[])],
    {stdio:'inherit',windowsHide:true});
}finally{
  if(fs.existsSync(metadata))fs.unlinkSync(metadata);
  fs.rmdirSync(scratch);
}



