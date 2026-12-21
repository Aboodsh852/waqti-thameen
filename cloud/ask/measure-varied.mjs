// Reproducible offline input size comparison using distinct paragraphs from the reader QA book.
// node cloud/ask/measure-varied.mjs [path/to/previous/cloud/ask]
import { pathToFileURL } from 'node:url';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import assert from 'node:assert/strict';

const {answer} = await import(process.argv[2] ? pathToFileURL(resolve(process.argv[2], 'worker.mjs')) : './worker.mjs');
const own = readFileSync(new URL('../../android/app/src/testDebug/resources/reading-sample.txt', import.meta.url),'utf8').trim().replace(/\r/g,'');
const rows = own.split('\n');
assert.equal(rows.length,new Set(rows).size);
const sources = rows.map((text,i)=>({
  book_id: 110000+i, page_id: 1200+i, text,
  citation: {markdown: '[على مهل ' + (i+1) + ' (ص ٩٠)](https://example.invalid)'},
}));
globalThis.fetch = async () => Response.json({result:{structuredContent:{evidence:{sources}}}});
const pick = 'وللقارئ دفتر صغير يكتب فيه ما أدهشه من الكتاب';
const excerpt = 'ويترك في الهامش مكانًا لسؤال يعود إليه في المساء';
const cases = [
  {mode:'ask', q:'ماذا يكتب القارئ في دفتر صغير؟'},
  {mode:'explain', own, pick},
  {mode:'summary', own},
  {mode:'quiz', own}
];
for (const c of cases) {
  let calls=0, characters=0, repeated=0;
  const AI={run:async (_,i)=>{
    const system=i.messages[0].content, input=i.messages[1].content;
    calls++;
    characters+=i.messages.reduce((n,m)=>n+m.content.length,0);
    if(i.stream || system.includes('يختبر فهم القارئ')) {
      const id = c.own ? 1 : input.split('\n\n').find(x=>x.includes('وللقارئ دفتر صغير'))?.match(/\[(\d+)\]/)?.[1];
      assert.ok(id && input.includes('وللقارئ دفتر صغير'));
      const written = c.mode==='quiz'
        ? '# ماذا يدوّن القارئ؟\n+ ما أدهشه من الكتاب\n- تاريخ الطبع\n- ثمن الكتاب\n- أسماء أصدقائه\n> 1 | '+pick+'\n'
        : '# يدوّن القارئ ما أدهشه من الكتاب.\n> '+id+' | '+pick+'\n# يترك في الهامش مكانًا لسؤال.\n> '+id+' | '+excerpt+'\n= يستعمل دفتره لجمع الفوائد والأسئلة.\n';
      repeated = input.split('وللقارئ دفتر صغير').length-1;
      if (!i.stream) return {response:written};
      return new Response('data: '+JSON.stringify({response:written})+'\n\ndata: [DONE]\n\n').body;
    }
    return {response:system.includes('أمين مكتبة')?'باب: آداب\nعبارة: دفتر صغير\nعبارة: يكتب فيه ما أدهشه':'١ نعم\n٢ نعم\n٣ نعم'};
  }};
  const a=await answer({AI}, {q:'',pick:'',own:'',title:'على مهل',author:'',before:'',scope:{books:[],cats:[]},...c},()=>{});
  const items=a.quiz || a.points;
  assert.equal(items.length,c.mode==='quiz'?1:2);
  assert.ok(items.every(p=>(p.cites || [p.cite]).every(c=>own.includes(c.quote))));
  console.log(JSON.stringify({mode:c.mode,calls,inputCharacters:characters,checkedItems:items.length,mentions:repeated}));
}
