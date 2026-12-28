import {fiqh,wanted,relevance,scopeMatch} from './fiqh.mjs';
import { evidence } from './evidence.mjs';
import { key, plain, words } from './shelf.mjs';
import { ready, excluded } from './ready.mjs';
import { card, matters } from './engine.mjs';
import { cited } from './cited.mjs';
import { demands, context } from './context.mjs';
import { library } from './study.mjs';

// Synonyms are for retrieval only. Each line adds a search path, never a ruling.
const lexicon=[
 [/تقسيط|اقساط|بالاجل/,'بيع:تقسيط/أجل/مؤجل'],
 [/استرجاع|ارجاع|رد السلعه/,'رد/خيار:عيب/سلعة/مبيع','إقالة:بيع'],
 [/سمسر|وسيط|عموله/,'سمسار/سمسرة/دلال:أجرة/جعل/بيع'],
 [/راتب|اجر الموظف/,'أجير:أجرة/إجارة'],
 [/قبض|قبل ان املك/,'بيع:قبض/ملك'],
 [/حواله|تحويل المال/,'حوالة:دين/مال'],
 [/مماطل|تاخر.*سداد/,'مطل:دين/غني'],
 [/تورق/,'تورق:بيع/عينة'],
 [/عربون/,'بيع:عربون/عربان'],
 [/قرض|اقتراض/,'قرض:منفعة/زيادة/ربا'],
 [/مسافر|السفر|سافرت/,'مسافر/سفر:قصر/إقامة/صلاة'],
 [/خلف.*(امام|مقيم)|اقتد/,'اقتداء/ائتمام:مقيم/إمام/مسافر'],
 [/صلاتين|اجمع.*صلا/,'جمع:صلاتين/صلاة'],
 [/ركع|سهو/,'صلاة:شك/سهو:ركعة/سجود'],
 [/فاتحه/,'قراءة:فاتحة:مأموم/إمام/صلاة'],
 [/مسبوق|ادركت.*(امام|ركوع)/,'مسبوق/إدراك:ركعة/ركوع/جماعة'],
 [/صايم|صائم|صيام|رمضان/,'صيام/صوم/صائم:رمضان/فطر'],
 [/نسي.*اكل|اكل.*ناسيا/,'أكل:ناسيا/نسيان:صائم/صيام'],
 [/حقن|ابره/,'حقنة/إبرة/حقن:صوم/صيام/صائم'],
 [/مرضع|حامل/,'حامل/مرضع:قضاء/صوم/فدية'],
 [/حلي|ذهب.*(البس|زينه)/,'زكاة:حلي/ذهب'],
 [/زكاه.*(راتب|مدخر)/,'زكاة:حول/مستفاد:مال'],
 [/فطره|زكاه الفطر/,'زكاة/صدقة:فطر'],
 [/جورب|شراب|خفين/,'مسح:جورب/جوربين/خفين'],
 [/وضوء|وضوئي|اتوضا/,'وضوء:نقض/حدث/طهارة'],
 [/تيمم/,'تيمم:ماء/صعيد'],
 [/اضحي/,'أضحية/أضاحي:ذبح/وقت'],
 [/عقيق/,'عقيقة:مولود/ذبح'],
 [/غيبه/,'غيبة:تحريم/ذكر'],
 [/حفظ الوقت|تنظيم.*وقت/,'وقت/زمان:حفظ/اغتنام'],
 [/انترنت|اونلاين|عبر الشبكه/,'عقد:اتصال/مجلس/وسائل'],
 [/ايجار|مستاجر/,'إجارة:منفعة/أجرة/مستأجر'],
 [/هديه|هبه/,'هبة:قبض/رجوع'],
 [/لقطه|وجدت.*مال/,'لقطة:تعريف/ضالة'],
 [/استئذان/,'استئذان:دخول/بيوت'],
 [/طلاق/,'طلاق:زوجة/عدة'],
 [/رضاع/,'رضاع:تحريم/رضعة'],
 [/وقف|واقف/,'وقف:شرط/واقف','شروط/شرط:واقف/واقفين'],
 [/اقاله/,'إقالة:فسخ/رفع/عقد'],
 [/ناسي|نسيان/,'نسيان/ناسيا:أكل/شرب/صوم'],
 [/شق عليه|مشقه/,'مشقة/يشق:مسافر/سفر:صوم/صيام'],
 [/نوم/,'نوم:يسير/خفيف/كثير:وضوء/حدث'],
 [/جمع التقديم|جمع التاخير/,'جمع:وقت:الأولى/الثانية'],
 [/سريه|جهريه/,'مأموم/مقتدي:سرية/جهرية:قراءة/يقرأ'],
 [/عقود|عقد|قبل البيع/,'عقد:بيع/مبيع']
];
export const topicOf=q=>lexicon.findIndex(([re])=>re.test(plain(q)));
const stop=new Set(words('ما من لي هل إذا كيف أن يجوز حكم في عند كان بين لماذا هو الذي ماحكم وماذا على هذا عليه عن رجل سؤال حال الفرق اريد رأي العلماء قول شخص معي قال كلام أقوال فيه خلاف'));
const legal=/حكم|يجوز|حرام|صلاه|صلي|الزكاه|الصوم|صيام|الصيام|مسح|ربا|رمضان|البيع|وضوء|يرث|الفقهاء|واجب|فقه|صحه|مذهب/;
const pack=t=>t.split(':').map(c=>c.split('/'));
export function plan(q,wide=false) {
  const clean=plain(q), expanded=lexicon.filter(([r])=>r.test(clean)).flatMap(([, ...ways])=>ways.map(pack)).slice(0,4);
  const keys=t=>[...new Set(words(t).filter(w=>w.length>=3&&!stop.has(w)))];
  const literal=keys(q),parts=demands(q),paths=[...parts.map(t=>keys(t).slice(-5).map(w=>[w])),literal.slice(0,5).map(w=>[w])].filter(x=>x.length);
  const definition=/^(?:ما (?:معني |تعريف |المقصود ب|ال(?!فرق|حكم|عمل|ذي))|ما (?:هي|هو) |.*يسمي )/.test(clean);
  if(definition&&literal.length)expanded.push([[literal[0]],["تعريف","معنى","اصطلاح"]]);
  const intent=wide?evidence(clean,literal):null;
  const ways=[...new Map([...paths.slice(0,3),...(intent?.ways||[]),...expanded].map(w=>[JSON.stringify(w),w])).values()];
  const terms=new Set(literal),all=new Set([...terms,...expanded.flat(2).flatMap(words)]);
  return {intent,definition,q:clean,parts,ways,terms,all,legal:legal.test(clean)||expanded.length>0};
}

const docs=new WeakMap();
export async function headings(B,store,plan,only) {
  if(!store)return [];
  let cached=docs.get(store);
  if(!cached){
    cached=store.get('h40/dict.bin').then(buf=>new Uint32Array(buf));
    docs.set(store,cached);cached.catch(()=>docs.delete(store));
  }
  const D=await cached;
  if(D[0]!==0x57415131||D[1]!==B.edition||D.length%3)throw Error('incompatible heading index');
  const lists=[];
  for(const word of plan.all){
    let lo=1,hi=D.length/3-1,k=key(word);
    while(lo<=hi){
      const mid=(lo+hi)>>>1,i=3*mid;
      if(D[i]===k){if(D[i+2]<=30000)lists.push([D[i+1],D[i+2],word]);break}
      if(D[i]<k)lo=mid+1;else hi=mid-1;
    }
  }
  const select=lists.sort((a,b)=>a[1]-b[1]).slice(0,8);
  const ranges=await Promise.all(select.map(([off,n])=>store.range('h40/post.bin',off*4,n*4)));
  const scores=new Map();
  ranges.forEach((buf,i)=>{
    const [,n,w]=select[i],v=(plan.terms.has(w)?1:.48)*Math.min(8,Math.log(1+D[2]/n));
    if(buf.byteLength!==n*4)throw Error('short heading list');
    for(const code of new Uint32Array(buf)){
      const at=code&0x7fffffff;
      scores.set(at,(scores.get(at)||0)+v+(code>>>31)*.45);
    }
  });
  const ranked=[...scores].sort((a,b)=>b[1]-a[1]),pick=[];
  for(const [at] of ranked){
    const {b,s}=B.book(at);
    if(only&&!only.has(b)||plan.legal&&!only&&s>7&&s!==19&&s!==14)continue;
    if(pick.filter(x=>x.b===b).length<2)pick.push({b,at});
    if(pick.length>=22)break;
  }
  return pick.map(x=>x.at);
}

// Match the situation in the passage itself, not just its chapter title.
const contrasts=[
 [/ناسيا|نسيان/,/ناسيا|نسي|نسيان/,/عامدا|متعمد/],
 [/السريه/,/سريه|يسر فيها|المخافته/,/جهريه/],
 [/الجهريه/,/جهريه|يجهر/,/سريه/],
 [/يسير/,/يسير|خفيف|قليل/,/كثير|ثقيل/],
 [/شق عليه|مشقه/,/مشقه|يشق|شق عليه|جهد/,/لا يشق/],
 [/قبل القبض|قبل قبض/,/قبل (?:ال)?قبض|لم يقبض|حتي يقبض/,/بعد (?:ال)?قبض/],
 [/خوفا علي نفسها/,/نفس|انفس/,/ولد/],
 [/خوفا علي ولد/,/ولد|رضيع|جنين/,/نفس/]
];
export function direction(s){
 const m=plain(s).match(/(مسافر|مقيم) (?:خلف|وراء|ب|مع|يقتدي ب|ياتم ب)\s*(?:ال)?(?:امام )?(?:ال)?(مسافر|مقيم)/);
 return m&&m[1]!==m[2]?m[1]:'';
}
function focus(p,text){
 const t=plain(text),a=direction(p.q),b=direction(t);
 let score=(p.intent?.score(t)||0)+(a&&b?(a===b?4:-8):0);
 for(const [ask,want,other] of contrasts)if(ask.test(p.q))
   score+=want.test(t)?2.6:other.test(t)?-3:-1;
 if(p.definition&&/تعريف|اصطلاح|معناه|عباره عن|هو ان|هي ان|حقيقه|وهو |وهي /.test(t))score+=1.6;
 return score;
}
function fitness(p,text){
  const got=new Set(words(text));let n=0;
  for(const t of p.all)if(got.has(t))n+=p.terms.has(t)?1:.22;
  return n;
}
async function links(B,F,q,p){
  // Fatwa collections can point to an original. Their own text is never a candidate.
  if(!p.legal||!F)return [];
  const ids=await matters(F,[q,'','',q],8,null);
  const cards=(await F.read(ids)).map(x=>card(x.line)).filter(c=>!excluded(c.t+' '+c.q+' '+c.a));
  return (await cited(B,cards,{most:3,each:2})).map(x=>x.at);
}
export async function findBooks(env,q,{only=null,hints=[],trace={},link=true,wide=false}={}){
  const {b:B,f:F}=library(env);await B.open();
  const p=plan(q,wide);
  if(!p.ways.length)return [];
  const headStore=env.INDEX_EDITION&&String(B.edition)!==String(env.INDEX_EDITION)?null:env.HEAD_STORE||(env.HEAD_INDEX==='1'?B.store:null);
  const fiqhStore=env.FIQH_INDEX==='1'&&String(env.INDEX_EDITION)===String(B.edition)?env.FIQH_STORE||B.store:null;
  if(fiqhStore)p.criteria=wanted(q);
  const probes=fiqh(B,fiqhStore,p,only).catch(()=>{trace.fiqhError=true;return []});
  const H=await headings(B,headStore,p,only).catch(()=>{trace.headError=true;return []});
  const groups=await B.look(p.ways.slice(0,wide?8:6),s=>only?18:p.legal?(s<=4||s===19?8:s===6||s===14?3:1):4,{only,one:!!only});
  const anchors=link&&!only?await links(B,F,q,p).catch(()=>[]):[];
  const pointers=await probes;
  trace.fiqh=pointers.length;
  if(!pointers.length)delete p.criteria;
  const base=new Map();
  const add=(at,n)=>base.set(at,(base.get(at)||0)+n);
  for(const list of groups.values())list.forEach(([at],i)=>add(at,1/(1+i*.22)));
  pointers.forEach((at,i)=>add(at,1.45/(1+i*.08)));
  H.forEach((at,i)=>add(at,1.25/(1+i*.09)));
  anchors.forEach(at=>add(at,1.1));
  for(const at of hints.slice(0,3))if(Number.isSafeInteger(at)&&at>=0&&at%1e8<B.parts[B.partOf(at)]?.n)add(at,.32);
  const rows=await B.read([...base.keys()]);
  const ranked=[];
  for(const x of rows){
    const [title='',author='']=B.names[x.b]||[];
    if((only&&!only.has(x.b))||ready(x)||excluded(title+' '+author+' '+x.text))continue;
    const chapter=x.head.split(' » ').at(-1), fields=fitness(p,chapter), body=fitness(p,x.text);
    if(!fields&&!body)continue;
    const score=relevance(p,x.text)+focus(p,x.text)+base.get(x.at)+fields*1.25+body+(p.legal ? (x.s<=4||x.s===19 ? .95 : x.s===5 ? -1.2 : -.7) : 0);
    ranked.push({x,score,title,author});
  }
  ranked.sort((a,b)=>b.score-a.score);
  Object.assign(trace,{heads:H.length,links:anchors.length,matched:ranked.length,top:ranked.slice(0,10).map(({x})=>x.at)});
  const unique=new Set(),seen=new Set(),final=[];
  // Overlap a few independent lookups on remote shelves. Consume results in rank order.
  const top=ranked.slice(0,wide?40:30),pending=new Map();
  for(const [i,{x,title,author,score}] of top.entries()){
    for(let j=i;j<Math.min(i+4,top.length);j++){
      if(!pending.has(j))pending.set(j,context(B,top[j].x,p.all,wide?p:null).catch(()=>null));
    }
    if(!only&&unique.has(x.b)&&final.length<4)continue;
    const unit=await pending.get(i);
    if(!unit?.complete||p.criteria!=null&&!scopeMatch(q,unit.quote)||excluded(unit.quote)||ready({...x,text:unit.quote}))continue;
    const id=plain(unit.quote).replace(/\s/g,'').slice(0,100);
    if(!id||seen.has(id))continue;
    const note=x.head.split(' » ').at(-1);
    const dispute=/اختلف|قولان|قولين|الخلاف بين|فيه خلاف|فيها خلاف|مذاهب/.test(plain(note+' '+unit.quote).replace(/(?:لا|بلا|غير|من غير|دون|ليس فيه|ليس فيها|عدم) خلاف/g,''));
    final.push({x,title,author,score:score*(wide ? .5 : .55)+fitness(p,unit.quote)+focus(p,unit.quote)+relevance(p,unit.quote),unit,dispute});
    unique.add(x.b);seen.add(id);
    if(final.length>=(wide?18:14))break;
  }
  return final.sort((a,b)=>b.score-a.score).slice(0,wide?18:10);
}
