import test from 'node:test';
import assert from 'node:assert/strict';
import {matchesFragment,attest,reopenSenses,verifyReading} from './semantic.mjs';

test('fragment lookup cannot hide a negation, a condition, a number, or a reversal',()=>{
  const q='يقرأ الكاتب رسالة صديقه بعناية';
  assert.ok(matchesFragment(q,'يقرأ الكاتب اليوم رسالة صديقه بعناية'));
  for(const prefix of ['لا','لن','إنما','إذا','بعد','بعض','٣'])
    assert.equal(matchesFragment(q,prefix+' '+q),false);
  assert.ok(!matchesFragment(q,'يقرأ صديقه رسالة الكاتب بعناية'));
  assert.ok(!matchesFragment('رسالة صديقه',q));
});

test('a book ID, a common title in two editions or a signature alone cannot attest a text',()=>{
  const text='هذه عبارة مصنوعة خصيصا لفحص منطق الشواهد في التطبيق';
  const cite=(b,title,quote)=>({b,p:1,title,quote});
  const a=cite(1,'كتاب الاختبار الأول','قال الجاحظ '+text);
  const result=b=>attest({verdict:'who',name:'الجاحظ',from:a,points:[{cites:[b]}]},text);
  assert.equal(result(cite(2,'كتاب الاختبار الثاني',a.quote)).length,2);
  for(const row of [cite(1,'عنوان آخر',a.quote),cite(2,a.title+' - ط جديدة',a.quote),
    cite(2,'عنوان آخر','قال الشافعي '+text),cite(2,'عنوان آخر','قال الجاحظ لا '+text),
    cite(2,'عنوان آخر','قال الجاحظ '+text.split(' ').slice(0,-1).join(' '))])
    assert.deepEqual(result(row),[]);
});

test('an old dictionary pointer cannot silently display a new entry',async()=>{
  const e={b:29511,p:12,h:'مسودة',s:['مسودة الكتاب: صيغة أولية قبل التحرير']};
  const X={open:async()=>{},read:async()=>new Map([[4,e]])};
  const row={i:4,k:0,p:12,b:e.b,w:e.h,t:'صيغة أولية قبل التحرير'};
  assert.equal((await reopenSenses(X,[row],e.h)).length,1);
  assert.deepEqual(await reopenSenses(X,[{...row,p:11}],e.h),[]);
  e.s[0]='تعريف مختلف';
  assert.deepEqual(await reopenSenses(X,[row],e.h),[]);
});

test('different names in two otherwise matching passages cause abstention',async()=>{
  const t='هذه عبارة مصنوعة خصيصا لفحص منطق الشواهد في التطبيق';
  const B={count:2,open:async()=>{},read:async ids=>ids.map(b=>({at:b,b,p:1,text:'قال '+(b===1?'الجاحظ':'الشافعي')+' '+t})),
    about:b=>({title:b===1?'كتاب الاختبار الأول':'كتاب الاختبار الثاني',author:'مؤلف'})};
  assert.equal((await verifyReading(B,{t},[1,2])).name,'');
});
test('an explicit gap needs a unique completion and fresh signed passages',async()=>{
 const {gapKey,resolveGap}=await import('./semantic.mjs');
 const key=gapKey('هذه عبارة مصنوعة لفحص … في برنامج البحث المحلي');
 const left='قال الجاحظ هذه عبارة مصنوعة لفحص ';
 const right=' في برنامج البحث المحلي';
 const fixture=second=>({count:2,open:async()=>{},
   read:async ids=>ids.map(b=>({b,at:b,p:1,text:left+(b===1?'الشواهد':second)+right})),
   about:b=>({title:b===1?'كتاب الفحص الأول':'كتاب الفحص الثاني',author:'مؤلف'})});
 assert.ok(key);
 assert.equal(gapKey('عبارة … قصيرة'), '');
 assert.equal(await resolveGap(fixture('الصفحات'),key,[1,2]),null);
 const found=await resolveGap(fixture('الشواهد'),key,[1,2]);
 assert.equal(found.name,'الجاحظ');
 assert.equal(found.evidence.length,2);
 assert.ok(!((await resolveGap(fixture('الشواهد'),key,[1]))?.name));
});
test('parallel wording keeps each speaker with its own distinct works',async()=>{
 const {gapKey,parallelReadings,resolveGap}=await import('./semantic.mjs');
 const key=gapKey('هذه عبارة مصنوعة لفحص … في برنامج البحث المحلي');
 const B={count:4,open:async()=>{},read:async ids=>ids.map(b=>({b,at:b,p:1,
   text:'قال '+(b<=2?'الجاحظ':'الشافعي')+' هذه عبارة مصنوعة لفحص '+(b<=2?'الأرقام':'المراجع')+' في برنامج البحث المحلي'})),
   about:b=>({title:'كتاب للتجربة '+['','الأول','الثاني','الثالث','الرابع'][b],author:'مؤلف'})};
 const ids=[1,2,3,4];
 assert.equal(await resolveGap(B,key,ids),null);
 const versions=await parallelReadings(B,key,ids);
 assert.deepEqual(versions.map(v=>v.name),['الجاحظ','الشافعي']);
 assert.deepEqual(versions.map(v=>v.evidence.map(e=>e.b)),[[1,2],[3,4]]);
});
test('explicit dictionary phrase needs a unique boundary-respecting match',async()=>{
 const {expression,rankEntries}=await import('./semantic.mjs');
 const e={b:29511,h:'قلم',p:8,s:['قلم التحرير: هيئة المراجعة اللغوية','أداة كتابة "قلم البريد"']};
 const X={open:async()=>{},under:()=>[1],read:async()=>new Map([[1,e]])};
 assert.equal((await expression(X,'قلم','يعمل في قلم التحرير')).k,0);
 assert.equal(await expression(X,'قلم','هذا قلم البريد'),null);
 assert.equal(await expression(X,'قلم','هذا قلم، التحرير مفيد'),null);
 e.s.push('قلم التحرير: أداة تنقيح الكتاب');
 assert.equal(await expression(X,'قلم','هذا قلم التحرير'),null);
 const choices=[{word:'قلم',definition:'قلم التحرير: فريق المراجعة'},{word:'قلم',definition:'أداة كتابة'}];
 assert.equal(rankEntries(choices,'قلم','كتب بالقلم')[0],choices[1]);
});
test('gap comparisons flag speaker and scope differences without transferring names',async()=>{
 const {compareGaps,gapKey}=await import('./semantic.mjs');
 const phrase=s=>'تجربة مصنوعة للبحث '+s+' في هذا البرنامج';
 const key=gapKey(phrase('…'));
 const check=(a,b)=>compareGaps(key,[{text:phrase(a),name:'أ'},{text:phrase(b),name:'ب'}]);
 const diff=check('قَبْل','بعد');
 assert.deepEqual(diff.spans,['قَبْل','بعد']);
 assert.ok(diff.flags.includes('راجع الترتيب والزمن'));
 assert.ok(diff.flags.some(f=>f.startsWith('اختلف')));
 assert.ok(check('لم يكتب','كتب').flags.includes('راجع النفي والاستثناء'));
 assert.ok(check('كل','بعض').flags.includes('راجع العدد والشمول'));
 assert.ok(check('إن كتب','كتب').flags.includes('راجع الشرط والتقييد'));
 assert.equal(check('كتب','أكثر من ثلاث كلمات'),null);
});

test('scope alerts compare the markers after conjunctions and preserve ambiguous numerals',async()=>{
 const {compareGaps,gapKey}=await import('./semantic.mjs');
 const p=s=>'هذه جملة تجريبية '+s+' في هذا البرنامج';
 const flags=(a,b)=>compareGaps(gapKey(p('…')),[a,b].map(s=>({name:'س',text:p(s)}))).flags;
 assert.deepEqual(flags('لم يذكر','ولم يذكر'),[]);
 assert.deepEqual(flags('ليسوا','فليسوا'),[]);
 assert.ok(flags('بعدها','قبلها').includes('راجع الترتيب والزمن'));
 assert.ok(flags('عشر','خمس').includes('راجع العدد والشمول'));
 assert.ok(flags('سائر','بعض').includes('راجع العدد والشمول'));
 assert.ok(flags('كلما','كتب').includes('راجع الشرط والتقييد'));
 assert.ok(flags('ليسوا','كتبوا').includes('راجع النفي والاستثناء'));
 assert.ok(flags('واحد','أحد').includes('راجع العدد والشمول'));
});

test('an explicit report may precede or follow the name but a denial is not a witness',()=>{
  const text='هذه عبارة بحثية مصنوعة لاختبار اختلاف طرق النقل';
  const cite=(b,start)=>({b,p:1,title:'كتاب '+(b===1?'أول':'ثان'),quote:start+' '+text});
  const check=start=>attest({verdict:'who',name:'الجاحظ',from:cite(1,'قال الجاحظ'),points:[{cites:[cite(2,start)]}]},text);
  for(const s of ['على ما قال الجاحظ','سمعت الجاحظ يقول','عن الجاحظ أنه قال','كان الجاحظ يقول','قال الجاحظ رحمه الله تعالى'])
    assert.equal(check(s).length,2,s);
  for(const s of ['عن الجاحظ','سمعت الجاحظ','ما سمعت الجاحظ يقول','ما قال الجاحظ','أنكر قول الجاحظ','لا يصح عن الجاحظ أنه قال','عن الجاحظ قال الشافعي','عن الجاحظ أنه قال لا'])
    assert.equal(check(s).length,0,s);
});
test('context supports distinct senses and grammatical labels are not fixed phrases',async()=>{
  const {rankEntries}=await import('./semantic.mjs');
  const choices=['وسيلة لشراء السلع','(شر) أحد أعضاء الجسم','(نت) جزء من النبات'].map(definition=>({definition,word:'تجربة'}));
  assert.equal(rankEntries(choices,'تجربة','فحص طبيب العظام موضع التجربة في الجسم')[0],choices[1]);
  assert.equal(rankEntries(choices,'تجربة','وجدت التجربة على غصن شجرة في الحديقة')[0],choices[2]);
  const rows=[{word:'أداة',definition:'مقدار'},{word:'أداة',definition:'اسم آلة من وزن: آلة لوزن البضاعة'}];
  assert.equal(rankEntries(rows,'أداة','استخدم التاجر أداة لوزن البضاعة')[0],rows[1]);
});


test('contextual scores cannot invent a definition or specialize an unrelated phrase',async()=>{
  const {contextualOrder}=await import('./semantic.mjs');
  const a={word:'اختبار',definition:'تجربة عامة'},b={word:'اختبار',definition:'قياس الأداء'};
  const c={word:'اختبار',definition:'اختبار القيادة: قياس المهارة'};
  const rows=[a,b,c],rank=(scores,q='جرى اختبار الأداء')=>contextualOrder(rows,scores,q,'اختبار');
  assert.equal(rank([0,.5,.4])[0],a);
  assert.equal(rank([-2,2,.4])[0],b);
  assert.equal(rank([-2,0,2])[0],a);
  assert.equal(rank([-2,0,2],'حضر اختبار القيادة')[0],c);
  assert.equal(rank([null,1,2])[0],a);
  assert.equal(rank([-1,0,3,4])[0],a);
  assert.equal(rows[0],a);
});
test('unseen gap lookup uses only visible words and checks both sides',async()=>{
 const {lookupGap,gapKey}=await import('./semantic.mjs');
 const q='كلمات على اليمين … كلمات على اليسار';
 const B={commonPages:async v=>{
    assert.deepEqual(v.map(s=>s.trim()),['كلمات على اليمين','كلمات على اليسار']);
    return [4,4,9];
 }};
 assert.deepEqual(await lookupGap(B,gapKey(q),q),[4,9]);
 assert.deepEqual(await lookupGap(B,gapKey(q),q+' زيادة'),[]);
});
test('supplemental dictionary entries are anchored and exclude illustrations and damaged fragments',async()=>{
 const {otherGlosses}=await import('./semantic.mjs');
 const X={open:async()=>{},under:()=>[4],read:async()=>new Map([[4,{h:'القلم',b:7028,p:99,at:'1/2',s:['أداة للتدوين','شرح يقال في سياق','عبارة (...)','مجرّد شاهد "كلام"']} ]])};
 const rows=await otherGlosses(X,'قلم');
 assert.equal(rows.length,1);
 assert.equal(rows[0].p,99);
 assert.equal((await otherGlosses(X,'علم')).length,0);
});

test('posting keys respect edition, offsets and first three tokens',async()=>{
  const {prefixPages}=await import('./semantic.mjs');
  const fs=await import('node:fs'),os=await import('node:os'),path=await import('node:path');
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'waqti-prefix-'));
  const file=path.join(dir,'tiny.bin');
  try{
    const q='الف باء جيم * دال هاء واو';
    let key=1;
    for(const w of q.split(' ').slice(0,3)){
      let h=0;for(const ch of w)h=(Math.imul(h,31)+ch.charCodeAt(0))|0;
      key=(Math.imul(key,31)+h)>>>0;
    }
    const header=8+4097*4,b=Buffer.alloc(header+16);
    b.writeUInt32BE(0x51544c33);b.writeUInt32BE(9,4);
    for(let i=(key>>>20)+1;i<=4096;i++)b.writeUInt32BE(2,8+4*i);
    b.writeUInt32BE(key,header);b.writeUInt32BE(30,header+4);
    b.writeUInt32BE(key,header+8);b.writeUInt32BE(50,header+12);
    fs.writeFileSync(file,b);
    assert.deepEqual(prefixPages(file,9,q),[30,50]);
    assert.deepEqual(prefixPages(file,9,q.replace('باء','غير')),[]);
    assert.throws(()=>prefixPages(file,11,q));
    fs.writeFileSync(file,b.subarray(0,-2));
    assert.throws(()=>prefixPages(file,9,q));
  }finally{if(fs.existsSync(file))fs.unlinkSync(file);fs.rmdirSync(dir);}
});
test('secondary glosses require strong evidence and cannot displace a positive primary',async()=>{
 const {contextualOrder}=await import('./semantic.mjs');
 const a={b:29511,word:'لفظ',definition:'دلالة أولى'},b={b:7028,word:'لفظ',definition:'دلالة ثانية'};
 const rank=s=>contextualOrder([a,b],s,'سياق لفظ','لفظ')[0];
 assert.equal(rank([.2,2.6]),a);
 assert.equal(rank([-2,1]),a);
 assert.equal(rank([-2,2]),b);
});

