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

import {fiqh,facets,scopeMatch,wanted} from './fiqh.mjs';
import {key as termKey} from './shelf.mjs';
test('a school name in a title cannot establish attribution and an owner is not a school',()=>{
 const q='ما مذهب الحنفية في المسألة؟';
 const h={...hit,title:'مذهب الحنفية'};
 assert.equal(scopeMatch(q,'قال المالكية بخلافه.'),false);
 assert.equal(scopeMatch('هل يلزم مالك البيت؟','ذكر أصحاب العقار.'),true);
 assert.equal(scopeMatch('ما قول المالكية؟','قال مالك البيت.'),false);
 assert.equal(scopeMatch('ما قول المالكية؟','قال مالك في بيع الدار.'),true);
 assert.equal(scopeMatch('ما قول الحنفية والشافعية؟','قال الحنفية.'),false);
 assert.equal(scopeMatch('ما قول الحنفية والشافعية؟','قال الحنفية والشافعية.'),true);
 assert.notEqual(result(q,[h],[h],{full:true,covered:[true]}).level,'sure');
});
test('fiqh routes preserve the edition, shelf selection, offsets and qualification cues',async()=>{
 const t=termKey('مكتب'),q='ما شرط فتح المكتب عند الحنفية؟',criteria=wanted(q);
 assert(criteria&1);assert(criteria&256);assert(facets('الا من استثني')&2);
 const B={edition:9,parts:[{n:5}],book:at=>({b:2+at})};
 const s=(version=9,buf=[1,1,2,257])=>({get:async()=>new Uint32Array([0x46495131,version,2,t,0,2]).buffer,range:async()=>new Uint32Array(buf).buffer});
 const p={criteria,terms:new Set(['مكتب']),all:new Set(['مكتب'])};
 assert.deepEqual(await fiqh(B,s(),p),[2,1]);
 assert.deepEqual(await fiqh(B,s(),p,new Set([3])),[1]);
 await assert.rejects(fiqh(B,s(8),p));
 await assert.rejects(fiqh(B,s(9,[1]),p));
 await assert.rejects(fiqh(B,s(9,[1,1,7,256]),p));
});
test('absent conditions and an unasked subgroup block complete acceptance',()=>{
 const check=(q,quote)=>{
  const h={...hit,unit:{...hit.unit,quote}};
  return result(q,[h],[h],{full:true,covered:[true]}).level;
 };
 assert.equal(check('هل تتم الاستعارة؟','تتم الاستعارة بالضوابط التي ذكروها.'),'near');
 assert.equal(check('هل يسمح للزوار بالدخول؟','يسمح للزوار بالدخول حال كونهم مسافرين.'),'near');
 assert.equal(check('هل يسمح للمسافرين بالدخول؟','يسمح للزوار بالدخول حال كونهم مسافرين.'),'sure');
});
test('consent must refer to the party named in the question',()=>{
 const q='هل يشترط رضا المحال عليه؟';
 for(const [quote,expected] of [['ورد ذكر المحال عليه ثم بحث المؤلف رضا المحال في المسألة.','near'],['يتناول الكتاب رضا المحال عليه في هذا الباب.','sure']]){
   const h={...hit,unit:{...hit.unit,quote}};
   assert.equal(result(q,[h],[h],{full:true,covered:[true]}).level,expected);
 }
});
import {blocks,targets,parseAnchors,anchoredInput,challenge,support,compatibleEvidence} from './anchors.mjs';
import {assess60} from './forty.mjs';
test('every requested part needs a real paragraph in a single unmodified quote',()=>{
 const q='متى يفتح المكتب وأين يقع؟',parts=demands(q);
 assert.equal(parts.length,2);
 const quote='يبدأ الدوام صباحا. '.repeat(10)+'\nيقع المكتب في المدينة. '.repeat(12);
 const h={...hit,unit:{...hit.unit,quote}};
 const spans=blocks(quote);
 assert(spans.length>1&&spans.length<=9);
 assert.equal(spans.map(s=>quote.slice(s.start,s.end)).join(''),quote);
 const parse=s=>parseAnchors({response:s},h,parts);
 assert.equal(parse('10110').full,false);
 assert.equal(parse('12010').full,false);
 assert.equal(parse('12100').full,false);
 assert.equal(parse('١٢١١٠').full,true);
 assert.equal(parse('11911'),null);
 assert.equal(parse('111'),null);
 assert.equal(parse('11111 text'),null);
 assert.equal(parseAnchors({response:'9110'},hit,['سؤال']),null);
 assert.equal(targets(['ما الفرق بين النحو والصرف؟']).length,2);
 const input=challenge(q,h,parts,parse('12110'));
 assert.equal(support(input,{answers:{proof0:{noul:1},complete:{noul:1}}}),0);
 assert.equal(support(input,{answers:{proof0:{noul:.99},proof1:{noul:.31},complete:{noul:.98}}}),.31);
 assert(!compatibleEvidence('ما حكم التصريح؟','يجوز التعريض.'));
 assert(!compatibleEvidence('ما حكم الفعل عمدا؟','هذا حديث عن الناسي.'));
});
test('the 60 ledger includes every ranking, evidence and confirmation request',async()=>{
 const q='متى يفتح المكتب؟',parts=[q];
 for(const reply of ['1110','1010','0110','9110']){
   const b=new Allowance({async run(m,x){
     return m.includes('gemma')?{response:reply,usage:{prompt_tokens:270,completion_tokens:4}}:{answers:{e0:{noul:.97}},usage:{input_tokens:320}};
   }},undefined,60);
   const best=await assess60(q,[hit],b,{parts},async()=>[]);
   const a=result(q,[hit],best.ranked,best.verdict);
   assert.equal(a.level==='sure',reply==='1110');
   assert(b.used<=60000000);
 }
 const input=anchoredInput(q,hit,parts),fee=ceiling('gemma',input);
 for(const [cost,ok] of [[60000000,true],[60000001,false]]){
   const b=new Allowance({}, {house:(cost-fee)/1e6,models:[],tokens:0},60);
   assert.equal(b.fits('gemma',input),ok);
 }
});
test('a borderline match must pass a separate source check before admission',async()=>{
 for(const confidence of [.87,.92]){
   const b=new Allowance({async run(m,x){
     return m.includes('gemma')?{response:'1110',usage:{prompt_tokens:300,completion_tokens:4}}:{answers:{e0:{noul:.71},proof0:{noul:confidence},complete:{noul:.99}},usage:{input_tokens:380}};
   }},undefined,60);
   const q='متى يفتح المكتب؟',best=await assess60(q,[hit],b,{parts:[q]},async()=>[]);
   assert.equal(result(q,[hit],best.ranked,best.verdict).level==='sure',confidence>.88);
   assert.equal(b.calls.length,3);
 }
});

test('distinguish priority, specific obligations and compound questions',()=>{
 assert(!compatibleEvidence('من أحق بالأمر؟','يجوز له فعله.'));
 assert(!compatibleEvidence('دفع زكاة مالها','زكاة الفطر.'));
 assert(compatibleEvidence('دفع زكاة الفطر','زكاة الفطر.'));
 assert(!compatibleEvidence('هل تهب؟','صدقة.'));
 assert(!compatibleEvidence('بيع الثمر','بيع البقول.'));
 assert(!compatibleEvidence('متى يجب نصف المهر قبل الدخول؟','نصف المهر.'));
 assert.deepEqual(targets(['هل يصح وهل يجزئ؟']),['هل يصح','هل يجزئ']);
});

test('the alternative heading is for retrieval only, and duplicate passages do not vote twice',async()=>{
 const {catalogue,combine}=await import('./anchors.mjs');
 const {candidate60}=await import('./forty.mjs');
 const q='هل يجوز بيع الكتاب عند الشافعية؟';
 assert.equal(catalogue(q),'بيع الكتاب');
 const h={...hit,unit:{...hit.unit,quote:'بيع الكتاب جائز.'}};
 assert.equal(candidate60(q,h),false);
 assert.equal(combine(q,[[h,h],[h]]).length,1);
 assert.equal(catalogue('هل يجوز؟'),'');
});
test('low rank requires a complete focused confirmation',async()=>{
 for(const score of [.2,.95]){
   const b=new Allowance({async run(m,x){
     return m.includes('gemma')?{response:'1110',usage:{prompt_tokens:300,completion_tokens:4}}:{answers:{e0:{noul:.24},proof0:{noul:score},complete:{noul:.98}},usage:{input_tokens:380}};
   }},undefined,60);
   const q='متى يفتح المكتب؟',best=await assess60(q,[hit],b,{parts:[q]},async()=>[]);
   assert.equal(result(q,[hit],best.ranked,best.verdict).level==='sure',score>.88);
   assert.equal(b.calls.length,3);
 }
});

test('do not misattribute the follower’s duty or a modern collection',async()=>{
 const {modernCollection}=await import('./ready.mjs');
 assert(modernCollection(0,'مجموع الفتاوى الجديدة'));
 assert(!modernCollection(0,'أحكام الطهارة'));
 assert(!compatibleEvidence('هل تجب القراءة على الإمام؟','يقرأ المأموم إذا سكت الإمام.'));
 assert(compatibleEvidence('هل تجب القراءة على الإمام؟','تجب على الإمام والمأموم.'));
 assert(!compatibleEvidence('كم عدد ركعات سنة الفجر؟','بعد الفجر ركعتان.'));
});

test('a comparison across books needs complete independent confirmations within the original allowance',async()=>{
 const {pairedReview}=await import('./forty.mjs');
 const other={...hit,x:{...hit.x,b:9876543},author:'ثان',unit:{...hit.unit,quote:'أيام العمل يفتح المكتب للموظفين.'}};
 for(const [digits,last,used,ok] of [['11110',.97,20,true],['11111',.97,20,false],['11110',.4,20,false],['11110',.99,59,false],['19110',.99,20,false]]){
   let count=0;
   const b=new Allowance({async run(m,x){
     return m.includes('gemma')?{response:digits,usage:{prompt_tokens:300,completion_tokens:5}}:{answers:{proof0:{noul:++count===1?.96:last},complete:{noul:.99}},usage:{input_tokens:200}};
   }},{house:used,tokens:0,models:[]},60);
   const q='متى يفتح المكتب؟';
   assert.equal(await pairedReview(q,hit,[hit],b,[q]),null);
   assert.equal(!!await pairedReview(q,hit,[other],b,[q]),ok);
   assert(b.used<=60000000);
 }
});

test('scope gates distinguish timing, reply, subsets and omitted subject',async()=>{
 const {facets,entail}=await import('./anchors.mjs');
 assert(!compatibleEvidence('متى ينتهي وقت الإخراج؟','وجوب الإخراج عند الفجر.'));
 assert(!compatibleEvidence('ما حكم رد السلام؟','السلام سنة.'));
 assert(!compatibleEvidence('هل مس المرأة ينقض؟','هذا في لمس المحرم.'));
 assert(!compatibleEvidence('ما حكم العمرة؟','إنها واجبة في الصلاة.'));
 assert(!compatibleEvidence('بين المصلي وسترته','بين يدي المصلي.'));
 assert(compatibleEvidence('ما حكم رد السلام؟','حكم رد السلام واجب.'));
 assert(facets('هل يصح العمل بغير إذن عند الجمهور؟').length>=3);
 const q='متى يفتح المكتب؟';
 const payload=entail(q,hit,[q],parseAnchors({response:'1110'},hit,[q]));
 assert(payload.state.includes(hit.unit.quote));
 assert.equal(support(payload,{answers:{complete:{noul:.99}}}),0);
});
test('scope audit records rejection without storing book text',async()=>{
 const b=new Allowance({async run(m){
  return m.includes('gemma')?{response:'1010',usage:{prompt_tokens:300,completion_tokens:4}}:{answers:{e0:{noul:.96}},usage:{input_tokens:380}};
 }},undefined,60);
 const q='متى يفتح المكتب؟',trace={checks:[]};
 const best=await assess60(q,[hit],b,{parts:[q],trace},async()=>[]);
 assert.equal(trace.checks[0].state,'scope');
 assert(!JSON.stringify(trace).includes(hit.unit.quote));
 assert.notEqual(result(q,[hit],best.ranked,best.verdict).level,'sure');
});

test('format recovery never retries negative evidence, missing confirmation or an exhausted allowance',async()=>{
 const {repairFormat}=await import('./forty.mjs');
 const q='متى يفتح المكتب؟';
 for(const [state,used,code,scope,ok] of [['invalid',12,'1A',.91,true],['scope',12,'1A',.99,false],['invalid',58,'1A',.99,false],['invalid',12,'1B',.62,false],['invalid',12,'9A',.99,false],['invalid',12,'1A or 2B',.99,false]]){
   const b=new Allowance({async run(m){
    return m.includes('gemma')?{response:code,usage:{prompt_tokens:220,completion_tokens:2}}:{answers:{proof0:{noul:.99},complete:{noul:.99},scope:{noul:scope}},usage:{input_tokens:230}};
   }},{house:used,models:[],tokens:0},60);
   const v=await repairFormat(q,[hit],b,[q],[{state,at:hit.x.at}]);
   assert.equal(!!v,ok);
   if(state!=='invalid'||used===58)assert.equal(b.calls.length,0);
   assert(b.used<=60e6);
 }
});

test('a single numerical example cannot stand for the full procedure',()=>{
 const q='ماذا يفعل من شك في عدد الركعات؟';
 assert(!compatibleEvidence(q,'شك هل هي ثلاث أم أربع فيأخذ بالثلاث.'));
 assert(!compatibleEvidence(q,'يبني على الأقل.'));
 assert(compatibleEvidence(q,'يبني على اليقين ويسجد للسهو.'));
});

test('a school mentioned only in a marginal gloss cannot establish attribution',()=>{
 assert(!compatibleEvidence('ما حكم المسألة عند الشافعية؟','بحث المسألة.\n[حاشية المؤلف]\nوقال الشافعي في أمر آخر.'));
 assert(compatibleEvidence('ما حكم المسألة عند الشافعية؟','قال الشافعي في المسألة.'));
});

test('an announced list cannot end at a single bullet',()=>{
 const intro='يشترط لصحة ذلك أمور وهو أمور:\n- أن يعلم.';
 assert(!compatibleEvidence('ما شروطه؟',intro));
 assert(compatibleEvidence('ما شروطه؟',intro+'\n- وأن يرضى.'));
});

test('distinguish how many from the last two letters of the word for ruling',async()=>{
 const {facets}=await import('./anchors.mjs'),{wanted}=await import('./fiqh.mjs');
 for(const q of ['ما حكم القراءة؟','ما حكم الترتيب عند الدخول؟','حكم العمل']){
   assert(!facets(q).some(x=>x.includes('المقدار')));
   assert.equal(wanted(q)&4096,0);
 }
 for(const q of ['كم صفحة؟','وكم صفحة؟','فكم صفحة؟']){
   assert(facets(q).some(x=>x.includes('المقدار')));
   assert(wanted(q)&4096);
 }
});
test('a labelled pointer is bounded, complete and not just a question',async()=>{
 const {directVerdict}=await import('./anchors.mjs');
 const check=s=>directVerdict({response:s},hit);
 assert.deepEqual(check('[١] A').indices,[1]);
 assert.equal(check('1B').split,true);
 assert.equal(check('0').full,false);
 for(const bad of ['[0]A','[1] A 2','1','1 A note','[1 A','1]B','9B','[1]'])assert.equal(check(bad),null);
 assert.equal(directVerdict({response:'1A'},{unit:{quote:'هل هو كذلك؟'}}),null);
});
test('preserve distinctions between permission, duty, incomplete enumeration and an unresolved counterargument',()=>{
 assert(!compatibleEvidence('هل يجوز الحضور؟','لا يجب عليه الحضور.'));
 assert(!compatibleEvidence('ما الحكم؟','اختلفوا على قولين: أحدهما المنع.'));
 assert(!compatibleEvidence('ما الحكم؟','كان من حجتك التي احتججت بها كذا.'));
 assert(compatibleEvidence('هل يجوز الحضور؟','لا يجب عليه الحضور، ولكن يجوز.'));
 assert(!compatibleEvidence('هل يشترط الترتيب؟','تسن النية.'));
});

test('reject a subset, a procedural example, an incomplete list and a count in place of a ruling',()=>{
 assert(!compatibleEvidence('ما حكم أواني غير المسلمين؟','لا بأس بأواني أهل الكتاب.'));
 assert(!compatibleEvidence('هل تصح الطهارة؟','-٣- إزالة الحائل ونحوهما.\n-٤- أن يصح القصد.'));
 assert(!compatibleEvidence('هل تجب المشاركة؟','ينضم المشاركون إلى المجموعة.'));
 assert(!compatibleEvidence('ماذا يفعل المتأخر؟','سجود السهو. مثاله كذا.'));
 assert(!compatibleEvidence('ما حكم الصلاة؟','أقلها ركعتان.'));
 assert(!compatibleEvidence('كم ركعة؟','ه، نقل هذا [بياض بالأصل].'));
 assert(compatibleEvidence('ما حكم الصلاة؟','سنة وأقلها ركعتان.'));
 assert(compatibleEvidence('هل تجب المشاركة؟','لا تجب المشاركة.'));
});


test('word selection respects Arabic word boundaries and ambiguous repeats', async()=>{
 const {selectedContext}=await import('./page.mjs');
 assert.equal(selectedContext('أعلام العلمين والعلم. هذا العَلَمُ جميل.', 'العلم').word,'العَلَمُ');
 assert.equal(selectedContext('العِلْم العَلَم', 'العلم').around,'');
 assert.equal(selectedContext('العِلْم العَلَم', 'العِلْم').word,'العِلْم');
});
test('dialect searches preserve topic, author and word context',async()=>{
 const {wordAsked}=await import('./facts.mjs');
 assert.equal(wordAsked('ما المقصود بالغسق؟').word,'الغسق');
 assert.match(wordAsked('شو يعني العين في جملة عين ماء؟').around,/ماء/);
 assert.equal(wordAsked('ما حكم بيع السيارة؟'),null);
 assert.equal(query('هاتلي أقوال الشافعي عن العلم').who,'الشافعي');
 const topic=query('بدي اقتباسات عن الصبر للشافعي');
 assert(!matchQuote('قال الشافعي: يقاس هذا النبات بالصبر الذي يصبغ الثياب.',topic));
 assert(!matchQuote('قال الشافعي: اشترى صبرة طعام بعشرة أصواع.',topic));
});
test('vowels and context rank dictionary definitions with page references', {skip:!process.env.WAQTI_LIB},async()=>{
 const env={...local(process.env.WAQTI_LIB),FORTY:'1'};
 for(const [q,pattern] of [
 ['شو يعني العَلَم؟',/راية|لواء/],['ما معنى العِلْم؟',/مسائل|إدراك/],
 ['ما معنى كلمة العين في جملة شربت من عين ماء؟',/ينبوع/],
 ['ما معنى كلمة العين في جملة أرسل القائد عينا يتجسس على العدو؟',/جاسوس/],
 ['ما معنى كلمة السكينة؟',/طمأنينة/],['ما معنى كلمة السُّرى؟',/ليل/],
 ['ما معنى السِّحر في اللغة؟',/يخفى/],['ما معنى السَّحَر في جملة استيقظت قبل الفجر؟',/الفجر/],
 ['ما معنى كلمة ليث؟',/أسد/],['ما معنى كلمة الغيث؟',/مطر/]]){
   const a=await answer(env,{mode:'ask',q,scope:{}},()=>{});
   assert.equal(a.kind,'words',q);
   assert(a.from?.b&&a.from?.p,q);
   assert.match(a.lead.replace(/[\u064b-\u065f\u0670ـ]/g,''),pattern,q);
   assert(!a.cost?.house);
 }
});

test('a heading, a remote name or a lone witness cannot confirm an attribution',async()=>{
 const text='القراءة في الصباح تسهل الدرس كل يوم';
 const check=async lines=>{
   const B={count:lines.length,open:async()=>{},counts:async w=>w.map(()=>9),
    look:async()=>new Map([[0,lines.map((_,i)=>[i,1])]]),about:()=>({title:'دفتر',author:'كاتب'}),
    read:async()=>lines.map((s,i)=>row(i,s+text+'.','باب الشافعي',i+1))};
   return verify(B,{ask:'said',text,who:'الشافعي'},{cite:(x,quote)=>({b:x.b,quote})});
 };
 for(const prefix of ['','قال الشافعي في كلام آخر ثم جاء في سياق مختلف في الباب التالي: ','لم يقل الشافعي: ']){
   assert.notEqual((await check(['قال الشافعي: ',prefix])).verdict,'said');
 }
 assert.equal((await check(['قال الشافعي: ','وقال الشافعي: '])).verdict,'said');
});
test('dictionary references, inflected forms and context retain the correct sense',{skip:!process.env.WAQTI_LIB},async()=>{
 const {facts}=await import('./facts.mjs');
 const env=local(process.env.WAQTI_LIB);
 for(const [q,re] of [['الجِمال',/الإبل/],['الجَمال',/صفة/],['الهجير',/النهار/],['السُهاد',/الأرق/],
 ['الوجيب',/خفق/],['اللسان في جملة يتحدث بلسان قومه',/لغة/],['القَدر في جملة منزلة الرجل',/مكانة/]]){
  const a=await facts(env,'ما معنى كلمة '+q+'؟',{});
  assert(a?.from?.p,q);
  assert.match(a.lead.replace(/[\u064b-\u065f\u0670ـ]/g,''),re,q);
 }
});

test('comparable explicit witnesses show the disagreement instead of deciding by repetition',async()=>{
 const text='يستعين القارئ بالهامش في ضبط أسماء الكتب';
 const lines=['قال الشافعي: ','وقال الشافعي: ','قال ابن سيرين: '];
 const B={count:3,open:async()=>{},counts:async w=>w.map(()=>9),
   look:async()=>new Map([[0,lines.map((_,i)=>[i,1])]]),about:i=>({title:'دفتر '+i,author:'كاتب'}),
   read:async()=>lines.map((s,i)=>row(i,s+text+'.','باب',i+1))};
 const a=await verify(B,{ask:'who',text},{cite:(x,quote)=>({b:x.b,quote})});
 assert.equal(a.verdict,'many');
 assert(!a.name);assert.match(a.lead,/الشافعي/);assert.match(a.lead,/سيرين/);
});
test('only a separately sourced longer wording may be suggested for a missing emphatic particle',async()=>{
 const text='ما قرأت في هذا الكتاب إلا رغبت في إتمامه';
 const check=async(names,insert)=>{
  const B={count:2,open:async()=>{},counts:async w=>w.map(()=>9),
    look:async()=>new Map([[0,[[0,1],[1,1]]]]),about:i=>({title:'دفتر '+i,author:'كاتب'}),
    read:async()=>names.map((n,i)=>row(i,'قال '+n+': '+text.replace('إلا',insert+' إلا')+'.','باب',i+1))};
  return verify(B,{ask:'who',text},{cite:(x,quote)=>({b:x.b,quote})});
 };
 const a=await check(['الشافعي','الشافعي'],'قط');
 assert.equal(a.verdict,'places');assert(!a.name);assert.match(a.lead,/بزيادة/);
 assert.match(a.from.quote,/قط/);assert.match(a.points[0].cites[0].quote,/قط/);
 for(const b of [await check(['الشافعي','ابن سيرين'],'قط'),await check(['الشافعي','الشافعي'],'لم')]){
   assert(!b.name);assert.doesNotMatch(b.lead,/بزيادة/);
 }
});
test('ambiguous words and a numerical usage alone do not establish a duration',{skip:!process.env.WAQTI_LIB},async()=>{
 const {facts}=await import('./facts.mjs'),env=local(process.env.WAQTI_LIB);
 for(const [q,re] of [['عين في جملة راقب تحركات العدو سرا',/جاسوس/],['الوَجْد في جملة اشتد شوقه لمحبوبه',/أحبه/],
 ['الأرق',/النوم/],['الحِلم',/الغضب/],['البأس',/الشدة/],['الرِّجل في جملة مشى عليها',/الفخذ/]]){
  const a=await facts(env,'ما معنى كلمة '+q+'؟',{});
  assert(a.from?.p);assert.match(a.lead.replace(/[\u064b-\u065f\u0670ـ]/g,''),re,q);
 }
 const period=await facts(env,'ما معنى كلمة العقد في جملة مضت عشرة أعوام؟',{});
 assert.equal(period.level,'near');assert.match(period.note,/العدد/);
 const amb=await facts(env,'ما معنى كلمة البَرّ؟',{});
 assert.equal(amb.level,'near');assert(amb.points.some(x=>/يابسة/.test(x.cites[0].quote)));
});

test('edition subtitles and alternate prepositions do not turn one work into two votes',async()=>{
 const text='يراجع القارئ آخر الفصل بعد فراغه منه';
 const B={count:2,open:async()=>{},counts:async w=>w.map(()=>9),look:async()=>new Map([[0,[[0,1],[1,1]]]]),
   about:i=>({title:i===1?'كتاب في أدب القراءة - الطبعة الأولى':'كتاب من أدب القراءة - طبعة أخرى',author:'كاتب واحد'}),
   read:async()=>[1,2].map(i=>row(i,'قال الشافعي: '+text+'.','باب',i))};
 const a=await verify(B,{ask:'who',text},{cite:(x,quote)=>({b:x.b,quote})});
 assert(!a.name);assert.notEqual(a.verdict,'who');
});

test('a mention of hadith inside a dictionary example does not request commentary',{skip:!process.env.WAQTI_LIB},async()=>{
 const {facts}=await import('./facts.mjs');
 const a=await facts(local(process.env.WAQTI_LIB),'ما معنى كلمة رواية في جملة نقل الحديث عن شيخه بالسند؟',{});
 assert.equal(a.kind,'words');
 assert.match(a.lead.replace(/[\u064b-\u065f\u0670ـ]/g,''),/نقل|روى/);
});

test('words inside quotation marks cannot be removed as trailing question text', async()=>{
  const {saying,person}=await import('./sayings.mjs');
  for(const line of ['أعددت هذا الكتاب لمن يحتاج إليه','أتحقق من صحة النقل فعلا','يقرأ الطفل هذا أم لا']){
    assert.equal(saying('من قائل «'+line+'»؟').text,line);
  }
  assert.notEqual(person('سفيان').name,'سفيان الثوري');
  assert.equal(person('سفيان بن عيينة').name,'سفيان بن عيينة');
});
test('a literal match beats a similar earlier line and an index pointer alone proves nothing',async()=>{
  const text='تصفحت كتابا عن الزراعة في صباح يوم مشمس';
  const part='تصفحت كتابا عن التجارة في صباح يوم مشمس';
  const B={count:4,open:async()=>{},counts:async w=>w.map(()=>9),
    look:async()=>new Map([[0,[[1,1]]]]),about:i=>({title:'دفتر '+i,author:'كاتب'}),
    read:async ids=>ids.map(i=>row(i,i===1?'قال آخر: '+part+'. قال الشافعي: '+text+'.':'قال الشافعي: '+(i===2?text:part)+'.','باب',i))};
  const run=async ids=>{
    B.commonPages=async()=>ids;
    return verify(B,{ask:'who',text},{cite:(x,quote)=>({b:x.b,quote})});
  };
  assert.notEqual((await run([3])).verdict,'who');
  const a=await run([2,3]);
  assert.equal(a.name,'الشافعي');
  assert.match(a.from.quote,/الزراعة/);
  assert.equal(a.places,2);
});
test('intersecting compressed postings handles repeated frequencies and offsets',async()=>{
 const {Stacks}=await import('./stacks.mjs');
 const B=new Stacks(null);B.open=async()=>{};
 B.parts=[{keys:true,k:1}];
 const {words}=await import('./shelf.mjs');
 const terms=['أشجار','مدرسة','بستان'];
 B.find=(_,w)=>terms.map(t=>words(t)[0]).indexOf(w);
 B.df=()=>10;
 const lists=[[0,2,5,6,9,75],[2,4,6,9,75],[6,9,75,80]];
 B.list=async(_,i)=>{
   let prev=-1;const bytes=[];
   for(const pos of lists[i]){
     let v=((pos-prev-1)<<1)|1;prev=pos;
     while(v>127){bytes.push((v&127)|128);v>>>=7}
     bytes.push(v,2);
   }
   return Uint8Array.from(bytes);
 };
 const pages=await B.commonPages(terms);
 assert.deepEqual(pages,[100000006,100000009,100000075]);
});
test('context expansion uses definitions only, with a bounded fallback on storage failure',async()=>{
 const {senses}=await import('./lexicon.mjs');
 const source={b:29511,h:'وَرَق',p:4,at:'1/4',s:['أجزاء خضراء في النبات.','ما يكتب عليه بالقلم.']};
 const adjacent={b:29511,h:'حِبر',p:6,s:['سائل يوضع في القلم "أجزاء خضراء في النبات"']};
 const X={open:async()=>{},under:w=>w==='ورق'?[1]:w==='حبر'?[2]:[],read:async ids=>new Map(ids.map(id=>[id,id===1?source:adjacent]))};
 const read=()=>senses(X,'ورق',{around:'ورق وحبر حبر',expand:true});
 const first=await read();
 assert.match(first[0].text,/القلم/);
 X.read=async ids=>{if(ids.includes(2))throw Error('offline');return new Map([[1,source]])};
 const fallback=await read();
 assert.equal(fallback[0].p,4);
});
test('quote links only read a compatible directory and a bounded candidate block',async()=>{
 const {quoteLinks,tokens}=await import('./sayings.mjs');
 const text='هذه جملة مصنوعة لفحص فهرس الأقوال الجديد';
 let tag=1;
 for(const token of tokens(text).slice(0,5)){
   let h=0;for(const c of token)h=(h*31+c.charCodeAt(0))|0;
   tag=(tag*31+h)>>>0;
 }
 const H=8+4097*4,data=new DataView(new ArrayBuffer(H+8));
 data.setUint32(0,0x51544c31);data.setUint32(4,313);
 for(let i=(tag>>>20)+1;i<=4096;i++)data.setUint32(8+4*i,1);
 data.setUint32(H,tag);data.setUint32(H+4,123);
 const store={range:async(_,i,n)=>data.buffer.slice(i,i+n)};
 assert.deepEqual(await quoteLinks(store,312,text),[]);
 assert.deepEqual(await quoteLinks(store,313,text),[123]);
 assert.deepEqual(await quoteLinks(store,313,'هذه جملة'),[]);
 data.setUint32(H,tag^1);
 assert.deepEqual(await quoteLinks(store,313,text),[]);
});
test('parallel readings keep the scope of a statement and never transfer a signature',async()=>{
 const {readings,sameReading}=await import('./readings.mjs');
 const {verify}=await import('./sayings.mjs');
 const text='يراجع الكاتب في كل يوم دفاتره قبل أن يرسلها إلى صاحبه';
 const alternate=text.replace('في كل يوم','كل يوم');
 assert.ok(readings(text).includes(alternate));
 for(const word of ['لا','إلا','إذا','قد','لم','لن','بعض','خمسة']){
   assert.equal(sameReading(text,alternate.replace('يراجع',word+' يراجع')),false);
 }
 const trial=async(other,variant)=>{
   const docs=['قال الجاحظ '+text,'قال '+other+' '+variant];
   const B={count:2,open:async()=>{},counts:async w=>w.map(()=>0),look:async()=>new Map(),
     read:async ids=>ids.map(at=>({at,b:at+1,p:3,text:docs[at]})),
     about:b=>({title:b===1?'الكتاب الأول للفحص':'الكتاب الثاني للفحص',author:'مؤلف'})};
   return verify(B,{ask:'who',text},{links:async()=>[0,1],cite:(x,quote)=>({b:x.b,quote})});
 };
 const result=await trial('الجاحظ',alternate);
 assert.equal(result.level,'near');
 assert.equal(result.verdict,'places');
 assert.equal(result.points[0]?.text,'صياغة قريبة');
 assert.ok(result.points[0].cites[0].quote.includes(alternate));
 for(const a of [await trial('الشافعي',alternate),await trial('الجاحظ','لا '+alternate),await trial('الجاحظ',alternate.replace('قبل','بعد'))]){
   assert.ok(!a.name);
   assert.ok(!a.points.some(p=>p.text==='صياغة قريبة'));
 }
});
test('two directly signed alternate texts are shown under their own wording',async()=>{
 const {verify}=await import('./sayings.mjs');
 const text='يفتح الكاتب في كل يوم دفتره ليراجع مواعيد اجتماعاته المقبلة';
 const other=text.replace('في كل يوم','كل يوم');
 const run=async speaker=>{
   const B={count:2,open:async()=>{},counts:async w=>w.map(()=>0),look:async()=>new Map(),
    read:async ids=>ids.map(at=>({at,b:at+1,p:1,text:'قال '+(at?speaker:'الجاحظ')+' '+other})),
    about:b=>({title:b===1?'الكتاب الأول للاختبار':'الكتاب الثاني للاختبار',author:'كاتب'})};
   return verify(B,{ask:'who',text},{links:async t=>t===other?[0,1]:[],cite:(x,quote)=>({b:x.b,quote})});
 };
 const a=await run('الجاحظ');
 assert.equal(a.level,'near');
 assert.equal(a.name,'');
 assert.equal(a.saying,'');
 assert.match(a.lead,/الجاحظ/);
 assert.ok(a.from.quote.includes(other));
 const b=await run('الشافعي');
 assert.ok(!b.name && !b.points.length);
});
