// Approximate matches are reading leads, never evidence for an attribution or a hadith grade.
import { depends } from './context.mjs';
import { key, plain, words } from './shelf.mjs';
import { tokens, person, one } from './sayings.mjs';
import { ready, excluded } from './ready.mjs';
import { clean, placed } from './study.mjs';
const stop=new Set(tokens('قال يقول من عن في أن إلى هذا على لم ما لما مما الذي به تلك كنت كان إذا بكل بمن أي هل لم هو أو أي له بها ذلك وكان كان يتم إذا إن فلا شيء إلا أنه أبي أنا كل حتى عند بعد وقد رحمه الله لا ليس له لك بها ولا هل قبل نحن إنما تكون عليك وما به عند أيها قد ثم بين بأن بهم كما الذي التي هذا الذي يعني صاحب عنده كأن أحد جدا فإنه وإنه فإن وهكذا بأنهما الذي انك لكن فيه بها ليس مثل'));
const fields=[
 'الوقت أوقات وقت الزمن زمان العمر عمرك ساعات ساعة الدهر',
 'اليوم يومه أيام أيامك يوم',
 'الإنسان إنسان آدم امرئ المرء امرؤ',
 'جزء بعضك بعض أجزاء أبعاض',
 'أشد أخطر أصعب أقسى أعظم',
 'أضاع ضيع إضاعة تضييع فوات ضياع أهدر هدر يضيع ضاع',
 'اغتنام انتهاز استغلال استثمار اغتنم يغتنم',
 'النفس الأنفس أنفسكم نفسك نفسه نفوسكم',
 'حاسبوا محاسبة الحساب تحاسبوا يحاسب',
 'الموت الممات وفاة يموت مات',
 'العلم التعلم تعلم العلم طلبه العلوم المعرفة',
 'الصبر اصبر صبر يصبر احتمال',
 'الدنيا الحياة دنياك دنياه',
 'الصديق صاحبك أصحابك الصاحب الرفيق الخليل رفيق الرفقاء',
 'قبل أولا سابق',
 'الكلام التحدث اللسان القول حديثك تكلم',
 'لمع يلمع لمعان لامع براق برق يبرق البريق',
 'اليد يد يديه يدك الأيدي كف الكف',
 'واحد واحدة وحده وحدها واحدة',
 'صفق يصفق تصفق تصفيق التصفيق تصفّق',
 'ذهب الذهب ذهبا',
 'السكوت الصمت سكت صمت يصمت',
 'حفظ صان صيانة احفظ يحفظ حافظ',
 'القلب القلوب قلبك قلبه',
 'المال الأموال مالك ماله',
 'العدو الأعداء أعدائي عدوك عدوي عداوة عداء أعداء',
 'الجهل الجاهل يجهل يجهله تجهل يجهلون جهل جاهلون المجهول',
 'الرغبة يرغب نرغب يريد يتمنى تتمنى نشتهي أمنية تمنيت',
 'ندركه يدركه يدرك أدرك إدراك نبلغ ينال يبلغه',
 'داء مرض علة أسقام أمراض',
 'دواء علاج يداوى يداوي طب أدوية تداوى',
 'أحمق حمق حماقة الحمقى حماقته',
 'يوقع يسقط سقط وقع الوقوع وقوع',
 'تحفظ تصون صان صنه صنته صنت حفظت تصنه تحفظه',
 'يحفظك يصونك صانك يحميك',
 'أخبار خبر أنباء نبأ ينبئك يخبرك',
 'يعلم تعرف أعلم أعرف أدري تعلمت',
 'الحفرة البئر الحفر بئرا حفرة',
 'يظهر يبين يكشف يبدي أبدى ستبدي تكشف',
 'مصيبة مصائب بلاء بلية بلاءك',
 'فائدة فوائد نفع منفعة منافع',
 'عزم عزيمة تصميم إرادة',
 'ينجح نجاح توفيق فلاح فوز ظفر',
 'يبذل جهد اجتهاد سعي يسعى يجتهد',
 'تجنّب اعتزل ابتعد اجتنب احذر',
 'السكينة الطمأنينة اطمئنان طمأنينة راحة',
 'الصحبة الصحب الأصحاب الصحاب الرفقة',
 'الفقر فقير الفقراء المحتاج المعوز',
 'المنزل الدار البيت بيوت المنزل دارك',
 'مقام موضع مكان موطن موضعه',
 'الحبس السجن سجني حبسي السجون',
 'الفرح السرور السعادة سعادة فرح مسرور',
 'الحزن الهم الغم الأحزان هموم',
 'العقل العقول عاقل العقلاء',
 'حصد يحصد يحصده حصاد حصده تحصد يحصدون',
 'زرع يزرع الزرع زرعه يزرعه تزرع',
 'القراءة اقرأ قراءة قرأ يقرأ المطالعة',
 'الكتاب الكتب كتبه كتابك',
 'خير أحسن أفضل افضل',
 'زاد ازداد يزيد زيادة يزداد',
 'نقص ينقص نقصان قل يقل',
 'العمل أعمال أفعال يعمل عمله',
 'الخير المعروف إحسان الإحسان',
 'الكسل التواني البطالة التكاسل',
 'صلاح إصلاح أصلح يصلح',
 'استعبدتم تعبدتم استعباد عبيدا',
 'الحق الصواب الحقيقة صواب',
 'الخطأ غلط الباطل خطأ',
 'دقائق أنفاس لحظات لحظة',
 'النية النيات نيته نيتك قصد القصد',
 'قيمة قدر ثمن قيمة',
 'شغلك تشغله اشتغل شغل مشغول يشغل',
 'حياة عيش معيشة عيشة',
 'انقضى مضى يمضي يذهب',
 'أدب التأدب آداب أدبك',
 'أحسن يحسن يحسنه يتقن يتقنه إتقان'
].map(x=>x.split(' '));
const form=x=>plain(x).replace(/ء/g,'').replace(/^[وف](?=ال)/,'').replace(/^(?:[كب]?ال|لل)/,'');
const lex=new Map();
for(const [i,g] of fields.entries())for(const x of g)lex.set(form(x),i);
const tidy=t=>t.replace(/[\s؟?،:!«»"….-]+$/,'').replace(/^[\s،:«»"]+/,'').trim();
const prophet=/النبي|الرسول|رسول الله|مصطفي|حديث|قران|الايه/;
export function query(q){
 const s=tidy(q.trim().replace(/[\u064b-\u065f\u0670\u0640]/g,'').replace(/\s+/g,' '))
   .replace(/^(?:هاتلي|هات لي|جيبلي|أعطيني|اعطيني) /,'هات ')
   .replace(/^(?:ابحثلي عن|دورلي على|فتش لي عن) /,'ابحث عن ')
   .replace(/^(?:مين حكى|مين صاحب) /,'مين قال ')
   .replace(/^شو في /,'هات ')
   .replace(/^(?:في |فيه )?(?:مقولة|عبارة|حكمة) (?:مش متذكرها|نسيت نصها|ما بتذكرها) (?:عن |فيها )?/,'مقولة معناها ');
 if(prophet.test(plain(s))||/فتوى|فتاوى|ما حكم|هل يجوز|مذاهب|الفقهاء/.test(s))return null;
 if(/^(?:ما )?حكم (?!عن |حول )|(?:أقوال|اقوال|قول|قال) (?:.* )?(?:في |عن )?(?:حكم |جواز |تحريم |وجوب |فتوى |مسألة )/.test(s))return null;
 const fragment=/^(?:(?:أبحث عن|ابحث عن|أريد|اريد|أذكر|اذكر|أتذكر|اتذكر|بدي|بتذكر|سمعت|قرأت|من قال|مين قال|في|فيه|في عندي|وين ألاقي|أين أجد|هات|مش متذكر|نسيت|دور لي على)\s+)?(?:(?:ال)?(?:مقولة|عبارة|حكمة|قول|كلام|مثل|نصا|قولا|كلمة|بيت شعر|اقتباس)\s*)?(?:بمعنى|معناها|معناه|فيها|فيه|مضمونها|مضمونه|تقول|يقول|قريب من|زي|شيء مثل|ما معناه|بما معناه|فيه كلمات|فيها كلمات)\s*[:،]?\s*(.+)$/.exec(s);
 if(fragment&&/^(?:(?:أبحث|ابحث|أريد|اريد|أذكر|اذكر|أتذكر|اتذكر|بدي|بتذكر|سمعت|قرأت|من قال|مين قال|وين|أين|هات|مش متذكر|نسيت|دور لي)|(?:(?:في|فيه|في عندي) )?(?:ال)?(?:مقولة|عبارة|حكمة|قول|كلام|مثل|نصا|قولا|كلمة|بيت شعر|اقتباس))/.test(s))
   return {ask:'similar',text:tidy(fragment[1]),who:''};
 const m=/^(?:(?:أريد|اريد|أعطني|اعطني|هات|ابحث لي عن|أبحث عن|ابحث عن|بدي|عطيني|وين ألاقي|أين أجد|اجمع لي|ما هي|ما|اذكر لي|أجمل|من)\s+)*(?:(?:أقوال|اقوال|كلام|حكم|حكمة|قول|مقولة|عبارات|عبارة|نصوص|كلمات|مقولات|اقتباسات|اقتباس)(?:ا|اً)?|ماذا قال|ماذا يقول|ما قاله|ما قال|شو حكى|شو قال)\s+(?:(.{2,48}?)\s+)?(?:في|عن|حول|بخصوص|بمعنى)\s+(.+)$/.exec(s);
 if(m){
   const suffix=!m[1]&&/^(.+?)\s+(ل(?:ابن |ل|أبي |أبو ).+)$/.exec(m[2]);
   const who=tidy(m[1]||suffix?.[2]||'').replace(/^ل(?=أب[يو] )/,'').replace(/^ل(?=ابن |ل)/,'').replace(/^ل(?=[^ا])/,'ال').replace(/\s+(?:رحمه الله|رضي الله عنه)$/,'');
   return {ask:'theme',who:/^(?:العلماء|السلف|الحكماء|بعض السلف|الصالحين|أهل العلم|الائمة|الأئمة|الحكماء والعلماء)$/.test(who)?'':who,text:tidy(suffix?.[1]||m[2])};
 }
 const a=/^(?:أبحث عن|ابحث عن|أريد|اريد|ابحث لي عن|وين|بدي|أتذكر|اتذكر|قرأت|سمعت|مين قال|من قال|من قائل|ما مصدر|أين وردت?|لمن)\s*(?:(?:مقولة|عبارة|حكمة|قول|كلام|مثل|نصا|قولا|كلمة|شيئا|شيء)\s*)?(?:بمعنى|معناها|معناه|فيها|فيه|مضمونها|مضمونه|تقول|يقول|قريب من|عن|زي|شيء مثل|ما معناه)\s*[:،]?\s*(.+)$/.exec(s);
 if(a)return {ask:'similar',text:tidy(a[1]),who:''};
 const bare=/^(?:(?:أريد|ابحث عن|أبحث عن|بدي|وين ألاقي|هات|ابحث لي عن|سمعت)\s+)?(?:مقولة|عبارة|حكمة|قول|مثل|اقتباس|بيت شعر)\s*[:،]?\s+(.+)$/.exec(s);
 if(bare&&tokens(bare[1]).length>=3&&!/^(?:العلماء|الأئمة|الفقهاء|ابن |أبي |الشيخ )/.test(bare[1]))return {ask:'similar',text:tidy(bare[1]),who:''};
 if(/^[«“"]/.test(q.trim())&&tokens(s).length>=3)return {ask:'similar',text:tidy(s),who:''};
 return null;
}
const stem=x=>words(x)[0]||x;
function concept(x){
 const f=form(x);
 if(lex.has(f))return '#'+lex.get(f);
 // A possessive suffix can be attached to an indexed topic.
 const base=f.replace(/(?:هما|كما|هم|كم|نا|ها|ه|ك|ي)$/,'');
 if(base.length>=3&&lex.has(base))return '#'+lex.get(base);
 return stem(x);
}
const closed=t=>!/[،؛:]\s*$/.test(t)&&!/\.\.\.|…/.test(t)&&
 ['«»','()','[]','“”'].every(pair=>t.split(pair[0]).length===t.split(pair[1]).length)&&t.split('"').length%2===1;
const neg=t=>tokens(t).filter(w=>/^(?:[وف]?لا|لم|لن|ليس|ليست|غير|بلا)$/.test(w)).length;
function concepts(t) {
 const seen=new Set(),out=[];
 const listWords=tokens(t),short=listWords.length<=6;
 for(const w of listWords){
  if(w.length<(short?2:3)||stop.has(w)&&w!=='قبل')continue;
  const id=concept(w);
  if(seen.has(id))continue;
  seen.add(id);
  const list=lex.has(form(w))?fields[lex.get(form(w))]:[];
  out.push({id,w,forms:[...new Set([w,form(w),...list])].slice(0,8)});
 }
 return out;
}
// A character transposition or a dropped letter are useful for finding a page,
// never to alter the quote. Only one edit is allowed and short words stay exact.
function near(a,b){
 if(a.length<5||b.length<5||Math.abs(a.length-b.length)>1)return false;
 if(b.length>a.length)return near(b,a);
 let i=0;while(i<a.length&&a[i]===b[i])i++;
 if(a.length>b.length)return a.slice(i+1)===b.slice(i);
 return a.slice(i+1)===b.slice(i+1)||(a[i]===b[i+1]&&a[i+1]===b[i]&&a.slice(i+2)===b.slice(i+2));
}
const mark=/[ء-ي\u064b-\u065f\u0670\u0640]+/g;
function occurrences(text){
 const out=[];
 for(const m of text.matchAll(mark)){
   const w=tokens(m[0])[0];if(!w)continue;
   out.push({w,k:one(w),id:concept(w),at:m.index,end:m.index+m[0].length});
 }
 return out;
}
const cue=/^(?:و|ف)?(?:قال|قالت|يقول|قول|انشد|قيل|كتب|روي|عن|يذكر|ذكر)$/;
const vague=/^(?:رحمه|الله|رضي|عنه|تعالي|الامام|الحافظ|شيخ|العلامه|الشيخ|الدين|الفقيه|القاضي|ابو|عبد)$/;
function namedAt(P,i,who){
 if(!who)return false;
 const a=P.slice(i+1,i+12).map(x=>x.k);
 for(const s of who.keys){
   const w=s.split(' ');
   if(s.length<4||['الحسن','شيخ الاسلام','احمد','سفيان','مالك','ابو بكر'].includes(s)&&who.name!==s)continue;
   for(let j=0;j<=Math.min(3,a.length-w.length);j++){
     if(j&&!vague.test(a[j-1]))break;
     if(w.every((t,n)=>a[j+n]===t)&&!['بن','بنت'].includes(a[j+w.length]))return j+w.length;
   }
 }
 return false;
}
export function matchQuote(text,ask,focus=concepts(ask.text)){
 if(!focus.length)return null;
 const p=occurrences(text),who=ask.who?person(ask.who):null,theme=ask.ask==='theme';
 const phrasing=tokens(ask.text).filter(w=>!stop.has(w)).map(form);
 const stated=neg(ask.text);
 let best=null;
 const starts=[];
 for(let i=0;i<p.length;i++){
   if(cue.test(p[i].w)){
     const named=namedAt(p,i,who);
     if((!theme||/^[وف]?(?:قال|انشد|يقول|قول|كتب|روي|ذكر)$/.test(p[i].w))&&(!who||named))starts.push([i,i+(named||0)+1,true]);
   }
   if(!theme&&!who&&focus.some(f=>p[i].id===f.id))starts.push([i,i,false]);
 }
 for(const [i,j,attributed] of starts.slice(0,64)){
   const got=new Map();let end=j,min=-1;
   for(let k=j;k<Math.min(p.length,j+(theme?46:Math.min(40,focus.length*3+10)));k++){
     if(attributed&&k>j+2&&cue.test(p[k].w)&&/[.؟!\n:]/.test(text.slice(p[k-1].end,p[k].at+1)))break;
     if(k>j&&/[.؟!]/.test(text.slice(p[k-1].end,p[k].at)))break;
     if(stop.has(p[k].w)&&p[k].w!=='قبل')continue;
     const f=focus.find(x=>x.id===p[k].id)||focus.find(x=>near(x.w,p[k].w));
     if(!f)continue;
     const v=form(p[k].w)===form(f.w)?1:stem(p[k].w)===stem(f.w) ? .92 : p[k].id===f.id ? .77 : .64;
     if((got.get(f.id)||0)>=v)continue;
     got.set(f.id,v);end=k;if(min<0)min=k;
   }
   const matched=got.size,need=theme?Math.max(1,Math.ceil(focus.length*.55)):Math.max(2,Math.ceil(focus.length*.6));
   if(matched<need||min<0)continue;
   // With two clues, a missing subject and a broad synonym often select an
   // unrelated sentence. A short match needs direct lexical evidence.
   if(!theme&&matched===2&&matched<focus.length&&Math.min(...got.values())<.8&&!got.has(focus[0].id))continue;
   if(!theme&&focus.some(f=>/^(?:واحد|واحده|اثنان|اثنتان|ثلاثه?|اربعه?|خمس[ه]?|ست[ه]?|سبعه?|ثمانيه?|تسعه?|عشره?)$/.test(form(f.w))&&!got.has(f.id)))continue;
   if(theme&&(!got.has(focus.at(-1).id)||min-j>28))continue;
   if(!theme&&focus.some(t=>t.w==='قبل')&&!got.has(concept('قبل')))continue;
   let left=i,right=end;
   if(!attributed)while(left>0&&i-left<35&&!/[.؟!\n]/.test(text.slice(p[left-1].end,p[left].at)))left--;
   while(right+1<p.length&&right-end<75&&!/[.؟!\n]/.test(text.slice(p[right].end,p[right+1].at)))right++;
   if(!attributed&&left>0&&!/[.؟!\n]/.test(text.slice(p[left-1].end,p[left].at)))continue;
   let more=0;
   while(right+1<p.length&&depends(text.slice(p[right+1].at,p[right+1].at+50))&&more++<3){
     right++;
     while(right+1<p.length&&right-end<75&&!/[.؟!\n]/.test(text.slice(p[right].end,p[right+1].at)))right++;
   }
   if(right+1<p.length&&depends(text.slice(p[right+1].at,p[right+1].at+50)))continue;
   let a=p[left].at;
   while(a>0&&/[«"(\[“]/.test(text[a-1]))a--;
   const z=p[right+1]?.at??text.length;
   if(right-end>=75)continue;
   const quote=text.slice(a,z).trim();
   if(!theme&&(/[؟?]\s*$/.test(quote)||/(?:حيض|حيضي|وضوئي|افطرت|صيامي|الطهاره|حكم البيع|المشتري|البايع|زكاه)/.test(plain(quote))&&!/(?:حيض|وضوء|صوم|صيام|الطهاره|بيع|زكاه)/.test(plain(ask.text))))continue;
   if(/(?:[:،؛]|\.{2,})\s*$/.test(quote)||/(?:النبي|رسول الله|الرسول)(?:\s|$|[،.:])|[ﷺ﵇]|صلي الله عليه وسلم/.test(plain(quote)))continue;
   if(quote.includes('…')||/صمّ?ت أذنا|(?:حدثنا|أخبرنا) [^]{0,80}حدثنا|رسول اللّه/.test(quote))continue;
   if(theme&&focus.length<=3&&![...got.values()].some(v=>v>=.92))continue;
   if(theme&&focus.length===1&&got.get(focus[0].id)===.64)continue;
   if(!theme&&focus.length<=3&&focus.some(f=>form(f.w)==='ذهبا')&&/ذهب (?:ال)?برق|ذهب .*ببصر/.test(plain(quote)))continue;
   if(theme&&form(ask.text)==='صديق'&&/شهاده|تصديق|الصديق منهم|خليفه/.test(plain(quote)))continue;
   if(theme&&form(ask.text)==='صبر'&&/يصبغ|يصفر|دواء|كحل|نبات|صبغ|صبره (?:طعام|حنطه|قمح)|امدادا|اصواعا/.test(plain(quote))&&!/البلاء|مصيبه|يصبر|الصابر/.test(plain(quote)))continue;
   if(!closed(quote))continue;
   if(right+1===p.length&&!/[.؟!؛»"]$/.test(quote))continue;
   if(theme&&/^[وف]?ذكر /.test(quote)&&!quote.includes(':'))continue;
   if(quote.length<16||quote.length>650||/[﴿﴾]|ﷺ|رسول الله|قال النبي/.test(quote))continue;
   if(!theme){
     const local=neg(text.slice(p[Math.max(left,min-2)].at,p[end].end));
     if(stated!==local&&!(stated>0&&stated===neg(text.slice(p[Math.max(left,min-4)].at,p[end].end))))continue;
   }
   if(!theme&&matched===2&&end-min>6)continue;
   const weight=[...got.values()].reduce((n,v)=>n+v,0)/focus.length;
   if(!theme&&matched===2&&focus.length===3&&(!got.has(focus.at(-1).id)||!got.has(focus[0].id))&&end-min>2)continue;
   const tight=matched>=2&&end-min<=focus.length+1;
   const explicit=/^[وف]?(قال|يقول|انشد)/.test(plain(quote));
   const literal=!theme&&phrasing.length>=2&&tokens(quote).filter(w=>!stop.has(w)).map(form).join(' ').includes(phrasing.join(' '));
   const conditional=!theme&&/^من\s/.test(plain(ask.text))&&focus.length<=3;
   if(conditional&&!/^[وف]?من$/.test(p[min-1]?.w||''))continue;
   const score=weight+(conditional&&end-min===1 ? .4:0)+(literal ? .22:0)-Math.min(.15,quote.length/3000)+(tight&&!theme ? .16:0)+(explicit ? .14:0)+(quote.includes(':') ? .06:0)+Number(attributed)*.1-Math.min(.24,(end-min)*.008)-(min-j)*.005;
   if(!best||score>best.score)best={score,quote,matched,attributed};
 }
 return best;
}
// Keep a small independent lane for aphorisms. Frequent legal or technical senses
// of two words can otherwise occupy all the first results.
const adab=new WeakMap();
function literature(B){
 if(!adab.has(B)){
   const selected=new Set();
   for(const [b,[title]] of Object.entries(B.names||{})){
     const t=plain(title);
     if(/الامثال|الحكم وال|الحكمه|ادب الدنيا|العقد الفريد|عيون الاخبار|المستطرف|الزهد|الادب|الاداب|المواعظ|المحاسن وال|ديوان |صيد الخاطر|مدارج السالكين/.test(t)&&!/القران|السنه|الحديث|التفسير/.test(t))selected.add(+b);
   }
   adab.set(B,selected);
 }
 return adab.get(B);
}
export function voiceStore(env,B){
 if(env.INDEX_EDITION&&B.edition&&String(B.edition)!==String(env.INDEX_EDITION))return null;
 return env.VOICE_STORE||(env.VOICE_INDEX==='1'?B.store:null);
}
const cache=new WeakMap();
async function voiceHits(B,store,who,focus){
 if(!store||!who||who.loose)return [];
 let d=cache.get(store);
 if(!d){d=store.get('v40/dict.bin').then(b=>new Uint32Array(b));cache.set(store,d);d.catch(()=>cache.delete(store))}
 const D=await d;
 if(D[0]!==0x57415132||D[1]!==B.edition||D.length%3)return [];
 const lists=[];
 for(const k of new Set(focus.slice(0,4).flatMap(f=>f.forms.flatMap(words)).map(t=>key(who.name+'|'+t)))){
   let a=1,z=D.length/3-1;
   while(a<=z){
     const m=(a+z)>>>1;
     if(D[m*3]===k){lists.push([D[m*3+1],D[m*3+2]]);break}
     if(D[m*3]<k)a=m+1;else z=m-1;
   }
 }
 const bag=new Map();
 await Promise.all(lists.slice(0,10).map(async ([a,n])=>{
  if(n>12000)return;
  const L=new Uint32Array(await store.range('v40/post.bin',4*a,4*n));
  if(L.length!==n)throw Error('short voice list');
  for(const at of L)bag.set(at,(bag.get(at)||0)+1);
 }));
 return [...bag].sort((a,b)=>b[1]-a[1]||a[0]-b[0]).slice(0,48).map(x=>x[0]);
}
// Pointers only. The verifier reopens every page and checks the full quotation.
export function moreWitnesses(B,store,who,text){
 return voiceHits(B,store,who,concepts(text));
}
const references=new WeakMap();
async function catalogue(store,B){
 if(!store)return null;
 if(!references.has(store))references.set(store,store.get('v40/aliases.json').then(buf=>JSON.parse(new TextDecoder().decode(buf))).catch(()=>{references.delete(store);return null}));
 const doc=await references.get(store);
 return doc?.meta?.edition===B.edition?doc:null;
}
const authorKey=s=>plain(s).replace(/[^ء-ي ]/g,' ').replace(/\s+/g,' ').trim();
export async function discover(B,ask,{store=null,only=null}={}){
 const focus=concepts(ask.text);let who=ask.who?person(ask.who):null;
 if(!focus.length||focus.length>20||prophet.test(plain(ask.who||''))||ask.ask==='grade')return null;
 await B.open();
 const aliases=await catalogue(store,B);
 if(ask.who&&aliases){
   const linked=B.names[aliases.people[key(authorKey(ask.who))]]?.[1];
   if(linked){who=person(linked);ask={...ask,who:linked}}
 }
 const df=await B.counts(focus.map(f=>f.w));
 const order=focus.map((f,i)=>({...f,count:df[i]})).sort((a,b)=>(a.count||1e9)-(b.count||1e9));
 const anchors=who?tokens(who.name).filter(w=>w.length>2&&!stop.has(w)&&w!=='ابن').slice(-2).map(x=>[x]):[];
 const main=order.slice(0,5).map(f=>[f.w]),wide=order.slice(0,4).map(f=>f.forms.slice(0,5));
 const ways=[main,wide];
 if(focus.length===1&&!who)ways.splice(1,1);
 if(ask.ask==='theme'&&who)ways.splice(0,ways.length,[...anchors,...main]);
 if(!who&&focus.length<=4&&focus.length>=2){
   const reduced=order.map(f=>[f.w,...f.forms.filter(w=>plain(w).length>=3&&plain(w).length<=f.w.length).sort((a,b)=>a.length-b.length).slice(0,3)]);
   ways.push(reduced);
 }
 if(focus.length>=3&&!who)ways.push(order.slice(0,3).map(f=>f.forms.slice(0,3)));
 if(anchors.length)ways.unshift([...anchors,...wide.slice(0,3)]);
 if(focus.length>2)ways.push(wide.slice(0,2));
 if(ask.ask==='theme')ways.push([['قال','يقول'],...anchors,...wide.slice(0,2)]);
 const classics=!only&&!who&&focus.length<=5&&ask.ask==='similar'?literature(B):null;
 const roots=order.map(f=>[f.w,...f.forms.filter(w=>form(w).length===3).slice(0,3)]);
 const narrow=roots.map(g=>[g.find(x=>form(x).length===3)||g[0]]);
 const L=[];
 const rank=async places=>{
 for(const x of await B.read(places)){
   if((only&&!only.has(x.b))||ready(x))continue;
   const {title,author}=B.about(x.b);
   if(excluded(title+' '+author+' '+x.text))continue;
   const h=matchQuote(x.text,ask,focus);
   if(h&&((x.torn&&x.text.trimStart().startsWith(h.quote))||(x.text.trimEnd().endsWith(h.quote)&&x.after&&depends(x.after.text))))continue;
   if(!h||!h.attributed&&ask.ask==='theme')continue;
   if(classics?.has(x.b))h.score+=.09;
   L.push({...h,cite:{b:x.b,p:x.p,at:placed(x),of:'book',chapter:x.head.split(' » ').at(-1),title:clean(title),author,quote:h.quote,here:false}});
 }
 };
 const known=await voiceHits(B,store,who,focus).catch(()=>[]);
 if(known.length)await rank(known);
 // Explicit attribution in two works with the requested terms is sufficient for
 // a list of reading leads. Sparse names still get the full text search.
 const direct=new Set(L.filter(x=>x.matched===focus.length&&x.attributed&&x.score>=.98).map(x=>aliases?.books?.[x.cite.b]??'b'+x.cite.b));
 if(direct.size<2){
   const distinct=plans=>[...new Map(plans.map(plan=>[JSON.stringify(plan.map(g=>[...new Set(g.flatMap(words))])),plan])).values()];
   const [found,special]=await Promise.all([B.look(distinct(ways),s=>only?80:[10,11,16,19].includes(s)?23:7,{only,one:!!only}),
     classics?.size?B.look(distinct([narrow,roots]),()=>40,{only:classics,one:true}).catch(()=>null):null]);
   const places=new Set([...(special?.get('all')||[]).map(x=>x[0]),...[...found.values()].flat().sort((a,b)=>b[1]-a[1]).slice(0,112).map(x=>x[0])]);
   for(const k of known)places.delete(k);
   await rank([...places]);
 }
 // If witnesses are sparse, search the author's own works as reading leads.
 // The author of a book may be quoting somebody else.
 if(who&&ask.ask==='theme'&&direct.size<2&&L.length<4){
   const ids=new Set(Object.entries(B.names).filter(([b,n])=>(!only||only.has(+b))&&n[1]&&authorKey(n[1])===authorKey(who.name)).map(([b])=>+b));
   if(ids.size){
     const rows=await B.look([main,wide],()=>24,{only:ids,one:true});
     const ps=await B.read([...rows.values()].flat().map(x=>x[0]));
     for(const x of ps){
       const {title,author}=B.about(x.b);
       if(!ids.has(x.b)||ready(x)||excluded(title+' '+author+' '+x.text))continue;
       for(const m of x.text.matchAll(/(?:^|(?<=[.؟!\n]))\s*([^.\n؟!]{25,460}[.؟!])/g)){
         const t=m[1].trim();
         if(/(?:النبي|رسول الله|الرسول)(?:\s|$|[،.:])|[ﷺ﵇]/.test(plain(t))||depends(t)||depends(x.text.slice(m.index+m[0].length).trim()))continue;
         if(!closed(t)||!t||/(?:^|[^ء-ي])[وف]?(?:قال |يقول |عن (?!كل ما |ما لا ))|[﴿﴾]|ﷺ|رسول الله|اعترض|فان قيل|…/.test(plain(t))||!m.index&&x.torn)continue;
         const W=occurrences(t);
         const hit=focus.filter(f=>W.some(w=>w.id===f.id));
         if(!hit.some(f=>W.some(w=>form(w.w)===form(f.w)))||!hit.includes(focus.at(-1))||hit.length<Math.ceil(focus.length*.6))continue;
         const direct=focus.filter(f=>W.some(w=>form(w.w)===form(f.w))).length;
         L.push({score:.71+.22*direct/focus.length,own:true,cite:{b:x.b,p:x.p,at:placed(x),of:'book',chapter:x.head.split(' » ').at(-1),title:clean(title),author,quote:t,here:false}});
         break;
       }
     }
   }
 }
 const seen=new Set(),ids=new Set(),out=[];
 for(const x of L.sort((a,b)=>b.score-a.score)){
   const k=plain(x.cite.quote).replace(/[^ء-ي]/g,'').slice(0,60);
   const work=aliases?.books?.[x.cite.b]??'b'+x.cite.b;
   if(seen.has(k)||ids.has(work)||x.score<Math.max(.52,L[0].score-.24))continue;
   out.push(x.cite);seen.add(k);ids.add(work);
   if(out.length>=5)break;
 }
 if(!out.length)return null;
 return {kind:'saying',level:'near',verdict:'places',free:true,ask:'where',saying:'',name:'',places:out.length,
  lead:ask.ask==='theme'?'هذه مواضع من الكتب في الموضوع الذي طلبته.':'وجدت عبارات قريبة مما تذكر، وقد يختلف اللفظ أو السياق.',
  note:'النصوص من الكتب بألفاظها. قد ينقل المؤلف كلام غيره، والتقارب في المعنى لا يثبت النسبة.',
  from:out[0],points:out.slice(1).map(c=>({text:'موضع قريب',kind:'place',cites:[c]}))};
}
