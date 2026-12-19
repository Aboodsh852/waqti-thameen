// Offline comparison. Pass the path of a checkout of cloud/ask as an optional argument.
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
import assert from 'node:assert/strict';

const {answer} = await import(process.argv[2] ? pathToFileURL(resolve(process.argv[2], 'worker.mjs')) : './worker.mjs');
const quote = 'ينبغي للإنسان أن يعرف شرف زمانه وقدر وقته فلا يضيع منه لحظة في غير قربة.';
const source = 'وتكون للإنسان ساعة يقرأ فيها، وساعة يراجع فيها ما كتب، وساعة يتأمل فيها ما تعلم، حتى يستقر في نفسه ولا ينساه. ';
const sources = Array.from({length:16}, (_,i)=>({
  book_id: 110000+i, page_id: 1200+i, text: quote + ' ' + source.repeat(12),
  citation: {markdown: `[الكتاب ${i+1} (ص ٩٠)](https://example.invalid)`},
}));
globalThis.fetch = async () => Response.json({result:{structuredContent:{evidence:{sources}}}});
const written = '# ينبغي صون الوقت.\n> 1 | ينبغي للإنسان أن يعرف شرف زمانه وقدر وقته\n# يحرص الإنسان على استغلال لحظاته.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حفظ الوقت واجب العناية.\n';
const cases = [
  {mode:'ask', q:'كيف يحفظ المرء زمانه؟'},
  {mode:'explain', own:quote+' '+source.repeat(46), pick:'ينبغي للإنسان أن يعرف شرف زمانه وقدر وقته'},
  {mode:'summary', own:quote+' '+source.repeat(14)},
];
for (const c of cases) {
  let calls=0, characters=0;
  const AI={run:async (_,i)=>{
    const system=i.messages[0].content;
    calls++;
    characters+=i.messages.reduce((n,m)=>n+m.content.length,0);
    if(i.stream) return new Response('data: '+JSON.stringify({response:written})+'\n\ndata: [DONE]\n\n').body;
    return {response:system.includes('أمين مكتبة')?'باب: آداب\nعبارة: شرف زمانه وقدر وقته':system.includes('الجواب القصير')?'نعم':'١ نعم\n٢ نعم\n٣ نعم'};
  }};
  const a=await answer({AI}, {q:'',pick:'',own:'',title:'كتاب تجريبي',author:'',before:'',scope:{books:[],cats:[]},...c},()=>{});
  assert.equal(a.points.length,2);
  assert.ok(a.points.every(p=>p.cites.length && p.cites.every(c=>quote.includes(c.quote))));
  console.log(JSON.stringify({mode:c.mode,calls,inputCharacters:characters,checkedPoints:a.points.length}));
}
