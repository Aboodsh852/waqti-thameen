import fs from 'node:fs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {library} from '../../cloud/ask/study.mjs';
import {local} from './local.mjs';

const [, ,root,file]=process.argv;
if(!root||!file)throw Error('Expected LIBRARY audit60.json');
const b=library(local(root)).b;
await b.open();
const rows=JSON.parse(fs.readFileSync(file,'utf8'));
let count=0;
for(const [i,row] of rows.entries()){
  assert.equal(row.n,i+1);
  assert.equal(!!row.original,row.level==='sure');
  for(const ref of [row.original,...row.more].filter(Boolean)){
    const seg=ref.segments;
    assert(seg.length>0&&seg.length<=64);
    const raw=await b.raw(seg[0].at,seg.length);
    assert.equal(raw.length,seg.length);
    assert.equal(raw[0].p,ref.page);
    assert.equal(b.names[ref.book][0],ref.title);
    const text=raw.map((a,j)=>{
      const {at,p,start,end}=seg[j];
      assert.equal(a.at,at);
      assert.equal(a.b,ref.book);
      assert.equal(a.p,p);
      assert.equal(a.head,raw[0].head);
      assert(Number.isInteger(start)&&Number.isInteger(end)&&start>=0&&start<end&&end<=a.text.length);
      if(j)assert.equal(start,0);
      if(j+1<seg.length)assert.equal(end,a.text.length);
      return a.text.slice(start,end);
    }).join(' ');
    assert.equal(createHash('sha256').update(text).digest('hex'),ref.sha256);
    count++;
  }
}
assert(count>0);
console.log({questions:rows.length,verifiedReferences:count,edition:b.edition});
