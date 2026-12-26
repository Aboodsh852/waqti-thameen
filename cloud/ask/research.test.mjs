import {verify} from './sayings.mjs';
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {contextAt,demands} from './context.mjs';
import {sentences} from './engine.mjs';
import {guard,ready} from './ready.mjs';
import {Allowance,ceiling,review,result,alternative,shortlist} from './forty.mjs';
import {memory} from './learning.mjs';
import {mark} from './exam.mjs';
import {query,matchQuote,discover} from './echo.mjs';
import {headings} from './finder.mjs';
import {answer} from './worker.mjs';
import {local} from '../../tools/ask/local.mjs';
import {existsSync} from 'node:fs';

test('short replies and late qualifications survive the candidate window',()=>{
 for(const term of ['لا.','نعم.','لم يصح.','بل العكس.','فيه خلاف.','إلا يومين.']){
   assert(sentences('هل يفتح المكتب؟ '+term+' يجب مراجعة الإدارة.').includes(term));
 }
 assert(sentences('يشرح المؤلف ساعات العمل والإجراءات المطلوبة. '.repeat(20)+'إلا في آخر يوم من الشهر.',500).at(-1).startsWith('إلا'));
});
test('joined questions, one punctuation mark, and missing punctuation',()=>{
 for(const [q,n] of [['متى أستلم الكتاب وأين أسلّمه؟',2],['هل تفتح المكتبة الجمعة وهل أستعير؟',2],['كيف أسجل وكم تبلغ الرسوم ومتى ينتهي التسجيل',3],['أين الفرع؟ ومتى يفتح؟ وكم عدد المقاعد؟ وكيف أحجز؟',4],['ما حكم صلاة المسافر؟',1],['هل يجوز الجمع بين الصلاتين؟',1]])assert.equal(demands(q).length,n,q);
});
const row=(at,text,head='باب',b=1)=>({at,p:at+1,page:String(at+1),b,head,text});
test('context can cross pages but not chapters or book IDs, with exact offsets',()=>{
 const a=row(10,'يجوز الدخول لكل زائر.'),b=row(11,'إلا في آخر يوم من الشهر.');
 const c=contextAt([a,b],10,new Set(['دخول']));
 assert(c.complete);assert.equal(c.end.p,12);assert.equal(c.quote,a.text+' '+b.text);
 for(const [i,s] of c.segments.entries())assert.equal(s.text,[a,b][i].text.slice(s.start,s.end));
 for(const other of [{...b,b:2},{...b,head:'باب آخر'}])assert.equal(contextAt([a,other],10,new Set()).quote,a.text);
 assert.equal(contextAt([row(0,'فإن قيل لا يفتح المكتب.')],0,new Set()).complete,false);
 assert.equal(contextAt([row(0,'الحالات التي يفتح فيها المكتب من غير')],0,new Set()).complete,false);
});
test('no witness can repair a contradictory lead in the exam',()=>{
 assert.equal(mark({need:[/الأحد/]},{lead:'يفتح يوم السبت.',points:[{cites:[{quote:'الأحد'}]}]}),0);
 assert.equal(mark({none:true},{none:true,err:'timeout'}),0);
});
test('modern transcript and excluded sources never authenticate the answer',()=>{
 const quote='السؤال\nأين المكتب؟\nالجواب\nفي المدينة.';
 assert(ready({b:18269,text:quote}));assert(ready({b:913,text:'وسئل الشيخ عن مسألة فأجاب: ...'}));
 const a=guard({from:{of:'book',b:18269,quote},level:'sure',lead:quote,points:[]});
 assert.equal(a.level,'books');assert.equal(a.points[0].kind,'fatwa');
 assert(guard({level:'sure',lead:'نقل',from:{of:'web',author:'دار الإفتاء المصرية'},points:[]}).none);
 assert.deepEqual(guard(guard(a)),a);
});
test('admission is atomic and unavailable usage remains reserved',async()=>{
 const input={state:'الوقت'},fee=ceiling('flash',input);let calls=0;
 const ai={async run(){calls++;return {}}};
 const b=new Allowance(ai,undefined,fee/1e6);
 await Promise.all([b.run('flash',input),b.run('flash',input)]);
 assert.equal(calls,1);assert.equal(b.used,fee);assert(!b.fits('flash',input));
 for(const micro of [39900000,40000000,40100000]){
   const limit=new Allowance(ai,{tokens:0,models:[],house:(micro-fee)/1e6});
   assert.equal(limit.fits('flash',input),micro<=40000000);
 }
 assert.throws(()=>ceiling('other',{}));
 const slow=new Allowance({run:()=>new Promise(()=>{})},undefined,40,5);
 assert.equal(await slow.run('flash',input),null);assert(slow.stopped);assert.equal(slow.used,fee);
});
const hit={x:row(1,'يفتح المكتب أبوابه أيام العمل.'),title:'كتاب',author:'مؤلف',unit:{quote:'يفتح المكتب أبوابه أيام العمل.',start:row(1,''),end:row(1,''),complete:true},vote:.99};
test('an incomplete verdict, unparseable output or sensitive case cannot become sure',async()=>{
 const q='هل يفتح المكتب وهل يوجد حارس؟';
 const no=new Allowance({run:async()=>({response:'wrong',usage:{prompt_tokens:100,completion_tokens:3}})});
 assert.equal(await review(q,hit,no),null);
 const a=result(q,[hit],[hit],{full:true,covered:[true,false]});
 assert.equal(a.level,'part');assert.equal(a.parts[1][1],false);
 assert.notEqual(result(q,[hit],[hit],{full:true,covered:[true,true]},{heavy:'راجع المختص'}).level,'sure');
 assert.equal(result(q,[hit],[hit],null).level,'books');
 assert.deepEqual(await shortlist(q,[{...hit,unit:{...hit.unit,complete:false}}],no),[]);
 assert.equal(alternative(q,[hit],null,no,'gemma'),null);
});
test('bounded learning needs distinct questions and forgets withdrawn evidence',async()=>{
 const d=new Map(),s={get:k=>d.get(k),put:(k,v)=>d.set(k,v),transaction:f=>f(s)};
 const k={edition:1,topic:5,at:17,id:'a'.repeat(64)};
 for(let i=0;i<2;i++)await memory(s,'learn',k,0);
 assert.deepEqual(await memory(s,'hints',k,1),[]);
 await memory(s,'learn',{...k,id:'b'.repeat(64)},1);
 assert.deepEqual(await memory(s,'hints',k,2),[17]);
 assert.deepEqual(await memory(s,'hints',{...k,edition:2},2),[]);
 assert.deepEqual(await memory(s,'hints',k,32*86400000),[]);
 await memory(s,'forget',k,3);assert.deepEqual(await memory(s,'hints',k,4),[]);
});
test('topic, speaker and approximate phrase are distinguished from hadith grading',()=>{
 assert.equal(query('أقوال ابن القيم عن الوقت').who,'ابن القيم');
 assert.equal(query('ماذا قال الشافعي في العلم؟').text,'العلم');
 assert.equal(query('أبحث عن مقولة معناها إهدار الزمن أشد من الموت').ask,'similar');
 assert.equal(query('ما صحة حديث عن العلم؟'),null);
 assert.equal(query('ما حكم البيع بالتقسيط؟'),null);
 assert.equal(matchQuote('قال الشافعي: البحث في الكتاب يحتاج إلى وقت.',query('أقوال ابن القيم عن الوقت')),null);
 assert(matchQuote('قال ابن القيم: نراجع النص في الوقت المحدد.',query('أقوال ابن القيم عن الوقت')));
 assert(!matchQuote('قال الكاتب: لا تفتح المكتبة اليوم.',{ask:'similar',text:'تفتح المكتبة اليوم'}));
});
test('approximate evidence cannot be promoted or assigned to a person',async()=>{
 const text='قال الكاتب: القراءة في الصباح تحفظ الأوقات وتعين على الدراسة.';
 const B={open:async()=>{},counts:async w=>w.map(()=>100),look:async()=>new Map([[0,[[3,1]]]]),read:async()=>[row(3,text)],about:()=>({title:'الدراسة',author:'كاتب'})};
 const a=await discover(B,{ask:'similar',text:'الدراسة في الصباح والقراءة'});
 assert.equal(a.level,'near');assert.equal(a.name,'');assert.equal(a.saying,'');assert(text.includes(a.from.quote));
 assert.equal(await discover(B,{ask:'grade',text:'الدراسة في الصباح والقراءة'}),null);
});
test('unavailable corpus cannot start the old writer, and mismatched indexes are rejected',async()=>{
 let n=0;const a=await answer({FORTY:'1',AI:{run(){n++}}},{mode:'ask',q:'سؤال'},()=>{});
 assert(a.none);assert.equal(n,0);
 await assert.rejects(headings({edition:2},{get:async()=>new Uint32Array([0x57415131,1,100]).buffer},{all:[]},null));
});
const root=process.env.WAQTI_LIB;
test('with the real book index and simulated reviewers, citations and chosen scopes survive', {skip:!root||!existsSync(root+'/k/head.json')},async()=>{
 const AI={run:async(m,i)=>m.includes('gemma')?{response:'110',usage:{prompt_tokens:400,completion_tokens:3}}:{answers:Object.fromEntries(Object.keys(i.questions).map(k=>[k,{noul:.96}])),usage:{input_tokens:320}}};
 const env={...local(root,process.env.WAQTI_HEADINGS),FORTY:'1',AI};
 const a=await answer(env,{q:'ما مدة المسح على الخفين للمسافر؟',mode:'ask',scope:{books:[427]},before:''},()=>{});
 assert(a.from);assert.equal(a.from.b,427);assert.equal(a.lead,a.from.quote);assert(a.cost.house<=40);
});

test('close readings do not vote for the speaker of an exact phrase',async()=>{
 const B={count:4,open:async()=>{},counts:async w=>w.map(()=>7),look:async()=>new Map([[0,[[2,1],[3,1],[4,1]]]]),about:()=>({title:'دفتر',author:'كاتب'}),
   read:async()=>[row(2,'قال الكاتب: القراءة في الصباح تسهل الدرس كل يوم.', 'باب',1),...[2,3].map(i=>row(i+1,'قال الشافعي: القراءة في المساء تسهل الدرس كل يوم.', 'باب',i))]};
 const a=await verify(B,{ask:'who',text:'القراءة في الصباح تسهل الدرس كل يوم'},{cite:(x,quote)=>({b:x.b,quote})});
 assert.equal(a.places,1);assert.notEqual(a.level,'sure');assert.equal(a.from.b,1);
});
test('unbalanced quotations, normalized attribution and qualifiers',()=>{
 const q={ask:'similar',text:'زوار المكتبة وقت الدوام'};
 for(const t of ['قال النّبي: زوار المكتبة وقت الدوام.','قال الكاتب: (زوار المكتبة وقت الدوام.','قال الكاتب: زوار المكتبة وقت الدوام:'])
   assert.equal(matchQuote(t,q),null);
 const y=matchQuote('قال الكاتب: زوار المكتبة وقت الدوام. إلا يوم الجمعة.',q);
 assert.match(y.quote,/الجمعة/);
 assert.equal(query('أبحث عن حكمة بمعنى من زرع فإنه يحصد').ask,'similar');
 assert.equal(query('أقوال عن العلم للشافعي').who,'الشافعي');
 assert.equal(query('بدي مقولة فيها الرفيق قبل الطريق').ask,'similar');
 assert.equal(query('حكم البيع في رمضان'),null);
});

test('proverb conditions and numbers stay part of the lookup',()=>{
 const ask=query('أبحث عن حكمة بمعنى من زرع فإنه يحصد');
 assert(!matchQuote('قال الكاتب: إذا باع الزرع قبل أن يحصد رجع إلى البائع.',ask));
 assert(!matchQuote('قال الكاتب: تستعمل اليد في التصفيق.',query('أريد عبارة فيها اليد الواحدة والتصفيق')));
 assert(matchQuote('قال الكاتب: من جد وجد.',query('بدي مقولة فيها من جد وجد')));
});

test('a different number of verified conditions cannot yield a lead',()=>{
 const a=result('أين المكتب ومتى يفتح؟',[hit],[hit],{covered:[true],full:true});
 assert.equal(a.level,'books');assert(!a.lead);
});

test('a strong pair of source matches needs no broad scan',async()=>{
 const {key}=await import('./shelf.mjs');
 const {person}=await import('./sayings.mjs');
 const src='قال ابن القيم: نراجع النص في الوقت المحدد.';
 const id=key(person('ابن القيم').name+'|وقت');
 const store={get:async n=>n.endsWith('json')?new TextEncoder().encode('{}').buffer:new Uint32Array([0x57415132,11,2,id,0,2]).buffer,
 range:async()=>new Uint32Array([31,44]).buffer};
 let scans=0;
 const B={edition:11,names:{},open:async()=>{},counts:async()=>[40],look:async()=>{scans++;return new Map()},
 read:async L=>L.map(k=>row(k,k===31?src:src.replace('نراجع','نقرأ'),'باب',k)),about:()=>({title:'دفتر',author:'كاتب'})};
 const a=await discover(B,query('أقوال ابن القيم عن الوقت'),{store});
 assert.equal(a.places,2);assert.equal(a.level,'near');assert.equal(scans,0);
});

test('legacy references with no type stay under the supplemental section',()=>{
 for(const from of [{author:'إسلام ويب'},{at:'فتوى ١١٩١'},{b:27107},{author:'الإسلام سؤال وجواب'}]){
   const a=guard({from,lead:'نص محفوظ',level:'sure',points:[]});
   assert.equal(a.level,'books');assert.equal(a.from,null);assert.equal(a.points[0].kind,'fatwa');
 }
});

import {assess} from './forty.mjs';
const options41=Array.from({length:10},(_,i)=>({...hit,x:{...hit.x,b:40000+i,at:i},title:'المصدر '+i}));
test('search can reach a later witness, without mixing partial verdicts or lowering admission', async()=>{
 const q='هل يفتح المكتب ومتى يغلق؟';
 for(const good of [2,6,-1]){
   let round=0,n=0;
   const b=new Allowance({async run(model,input){
     if(model.includes('gemma')){
       const id=Number(input.messages[0].content.match(/المصدر (\d+)/)[1]);
       return {response:id===good?'1110':n++%2?'0110':'1010',usage:{prompt_tokens:200,completion_tokens:4}};
     }
     round++;
     return {answers:Object.fromEntries(Object.keys(input.questions).map((k,i)=>[k,{noul:round===1&&good===6?.879:.99-i*.01}])),usage:{input_tokens:400}};
   }});
   const {ranked,verdict,reviews}=await assess(q,options41,b);
   const a=result(q,options41,ranked,verdict);
   assert.equal(a.level,good<0?'part':'sure');
   if(good>=0)assert.equal(ranked[0].x.at,good);
   assert(reviews<=4&&b.used<=40000000&&b.calls.length<=6);
 }
});
test('reverse direction, budget exhaustion and a missing meter block admission',async()=>{
 const q='هل يتم المقيم خلف الإمام المسافر؟';
 const reverse={...hit,unit:{...hit.unit,quote:'هذا باب المسافر خلف المقيم وما يتعلق بذلك.'}};
 assert.notEqual(result(q,[reverse],[reverse],{full:true,covered:[true]}).level,'sure');
 for(const max of [0,40]){
   const b=new Allowance({async run(){return {answers:{e0:{noul:1}}}}},undefined,max);
   const best=await assess(q,options41,b);
   assert.equal(best.verdict,null);assert.equal(b.calls.length,max?1:0);
 }
});

test('a journal fatwa or a transcribed caller is not a primary answer even with unanimous votes',()=>{
  for(const [head,quote] of [['من فتاوى الشيخ » باب','هذا نقل من مجلة مطبوعة.'],['باب','السائل: متى يفتح المكتب؟ الشيخ: في الصباح.'],['باب','السؤال\nهل يفتح المكتب؟\nالجواب\nنعم.']]){
    const h={...hit,x:{...hit.x,head},unit:{...hit.unit,quote}};
    const a=result('متى يفتح المكتب؟',[h,options41[1]],[h],{full:true,covered:[true]});
    assert.equal(a.level,'books');assert(!a.from);assert(!a.points.some(p=>p.cites.some(c=>c.quote===quote)));
  }
});

test('an omitted unit or one side of a disputed issue cannot become a complete comparison',()=>{
 const check=(q,quote)=>{
   const h={...hit,unit:{...hit.unit,quote}};
   return result(q,[h],[h],{full:true,covered:[true]}).level;
 };
 assert.equal(check('ما مدة الاستعارة؟','للطالب ثلاثة وللمعلم يوم.'),'near');
 assert.equal(check('ما مدة الاستعارة؟','للطالب ثلاثة أيام وللمعلم يوم.'),'sure');
 assert.equal(check('ما موضع الخلاف؟','اختلف الشراح فمنعه جمع منهم.'),'near');
 assert.equal(check('ما موضع الخلاف؟','اختلف الشراح فمنعه جمع منهم وأجازه آخرون.'),'sure');
});

test('optional last review uses the 40–50 window once, never for weak evidence or sensitive cases',async()=>{
 const q='متى يفتح المكتب؟';
 const long={...hit,unit:{...hit.unit,quote:'يفتح المكتب أيام العمل. '.repeat(32)}};
 for(const [limit,vote,heavy,expected] of [[40,.98,'',false],[50,.98,'',true],[50,.87,'',false],[50,.98,'خاصة',false]]){
   const ai={async run(m,input){return m.includes('gemma')?{response:'110',usage:{prompt_tokens:300,completion_tokens:3}}:{answers:{e0:{noul:vote}},usage:{input_tokens:500}}}};
   const budget=new Allowance(ai,{house:20,tokens:0,models:[]},limit);
   const best=await assess(q,[long],budget,'gemma',{heavy});
   assert.equal(Boolean(budget.finalCall),expected);
   assert.equal(result(q,[long],best.ranked,best.verdict,{heavy}).level==='sure',expected);
   assert(budget.used<=limit*1e6);
   if(expected){
     const reserved=budget.calls[1].reservation+budget.calls[0].actual+20000000;
     assert(reserved>40000000&&reserved<=50000000);
     assert(!budget.fits('flash',{}));assert(!budget.canExtend('gemma',{max_completion_tokens:1}));
   }
 }
});
import {recover} from './forty.mjs';
import {evidence} from './evidence.mjs';
test('the wider index looks for both sides and the decisive condition',()=>{
 const c=evidence('ما الفرق بين التعجيل والتاخير',['تعجيل','تاخير']);
 assert(c.score('هذه حال التعجيل وأما التأخير فله حكم.')>c.score('هذه حال التعجيل.'));
 const a=evidence('قبل قبض السلعه',['قبض']);
 assert(a.score('قبل قبض السلعة')>a.score('بعد البيع'));
});
test('recovery spends only the original balance and needs a fresh complete passage',async()=>{
 const q='متى يفتح المكتب؟',parts=demands(q);
 const next={...options41[2],unit:{...hit.unit,quote:'يفتح المكتب من الساعة الثامنة يوم الأحد.'}};
 for(const [max,house,stopped,reply,ok] of [[40,0,false,'110',false],[50,39,false,'110',false],[50,0,true,'110',false],[50,12,false,'100',false],[50,12,false,'110',true]]){
   const budget=new Allowance({async run(m,input){
     if(m.includes('gemma'))return {response:reply,usage:{prompt_tokens:420,completion_tokens:3}};
     assert(!input.state.includes(hit.unit.quote));
     return {answers:{e0:{noul:.99}},usage:{input_tokens:360}};
   }},{house,tokens:0,models:[]},max);
   budget.stopped=stopped;
   const r=await recover(q,[hit],budget,parts,async()=>[hit,next]);
   assert.equal(!!r,ok);
   if(ok)assert.equal(r.answer.lead,next.unit.quote);
   if(stopped||max===40||house===39)assert.equal(budget.calls.length,0);
   assert(budget.used<=max*1e6);
 }
});
test('a damaged word of negation cannot be accepted even with two votes',()=>{
 const h={...hit,unit:{...hit.unit,quote:'قال: «لا يل له أن يغلق الباب».'}};
 assert.notEqual(result('هل يغلق الباب؟',[h],[h],{full:true,covered:[true]}).level,'sure');
});
test('a new debt condition and an interrupted enumeration defeat direct admission',()=>{
 for(const [q,quote] of [['هل يجوز دفع الزكاة للقريب؟','سئل عن قريب فقير عليه دين فأجاب بجواز ذلك.'],['كيف ينظم المكتب؟','لعدة أمور: أولا: يجب إغلاق الباب.']]){
   const h={...hit,unit:{...hit.unit,quote}};
   assert.equal(result(q,[h],[h],{full:true,covered:[true]}).level,'near');
 }
});
