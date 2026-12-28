// Terms, school references and qualification cues guide retrieval only.
// An author's school or a reported opinion cannot establish attribution.
export const cues=[
 /شرط|يشترط|اذا |ان كان|متي |بشرط|ما دام/,
 /(?:^| )الا |يستثني|غير ان|ما لم|بخلاف|لكن |دون |باستثناء/,
 /لا يجوز|يحرم|حرام|لا يحل|ينهي|لا يصح|باطل|لا يجز|يبطل|لا يلزم|لا تجب|لا يجب/,
 /يجوز|يجب|وجب |فرض |يصح|يلزم|مباح|جايز|يكره|يستحب|مندوب|يجزي|يسن |عليه ان/,
 /اختلف|الخلاف|قولان|قولين|القول الثاني|مذهب|الجمهور|اقوال|خالف/,
 /اتفق|اجمع|لا خلاف|بلا خلاف|اجماع/,
 /اصطلاح|تعريف|معني |المراد|عباره عن|صورته|هو ان|هي ان/,
 /الفرق|بخلاف|واما |والثاني|احدهما|فاما |والراجح|والصحيح/,
 /الحنفي|الاحناف|ابو حنيفه|ابي حنيفه|ابا حنيفه/,
 /المالكي|مالك |مالكا |ابن القاسم/,
 /الشافعي|الشافعيه/,
 /الحنبل|الحنابل|الامام احمد|احمد بن حنبل/,
 /مده |ايام|يوما|سنه |عده |شهر|ليله|يوم |وقت |ثلاث|اربع|مرات/,
 /قبل |بعد |حتي |اول |عقب |فور |ثم /,
 /دليل|لقوله|لحديث|حجه|استدل/,
 /ناسيا|عمدا|نسي|خطا|جاهل|عذر|مضطر|مشقه|قدرته|عجز/
];
export function facets(t){
 let mask=0;
 for(let i=0;i<cues.length;i++)if(cues[i].test(t))mask|=1<<i;
 return mask;
}

import {key,plain,words} from './shelf.mjs';
const schoolLabels=[
 /الحنفي[ه]?|الاحناف|(?:ابو|ابي|ابا) حنيفه/,
 /المالكي[ه]?|(?:الامام |قال |راي |مذهب |عند |قول |روي |عن |وقال |ذهب )مالك(?:ا)?(?:[\s،:.)]|$)/,
 /الشافعي[ه]?/,
 /الحنبل[ي]?|الحنابله|الامام احمد|احمد بن حنبل/
];
export function requestedSchools(question){
 const t=plain(question).replace(/مالك (?:العقار|السلعه|البيت|المال|الشقه|الارض|السياره|الدابه|المتجر)/g,'');
 return schoolLabels.reduce((m,re,i)=>re.test(t)?m|(1<<(i+8)):m,0);
}
export function scopeMatch(q,text){
 const need=requestedSchools(q);
 if(!need)return true;
 const t=plain(text).replace(/مالك (?:العقار|السلعه|البيت|المال|الشقه|الارض|السياره|الدابه|المتجر)/g,'');
 return schoolLabels.every((re,i)=>!(need&(1<<(i+8)))||re.test(t));
}
const junk=new Set(words('حكم عند فقهاء العلماء دليل قول مذهب مالك الحنفية الأحناف الشافعي الشافعية المالكية الحنابلة الحنبلي الإمام أحمد الجمهور يشترط يجوز يجب ما حكم متى كيف يصح تجب هل على الذي التي قبل بعد إذا عنها بين الفرق كان يكون شروط'));
export function wanted(q){
 const t=plain(q);
 let mask=requestedSchools(t);
 if(/شرط|اذا|ان كان/.test(t))mask|=1;
 if(/الا |استثن|عذر|دون |بغير|غير |مع عدم/.test(t))mask|=2;
 if(/خلاف|المذاهب|جمهور|اختلف/.test(t))mask|=16;
 if(/اتفق|اجماع/.test(t))mask|=32;
 if(/معني|تعريف|اصطلاح/.test(t))mask|=64;
 if(/الفرق|يختلف|مقارنه/.test(t))mask|=128;
 if(/متي|(?:^|\s)[وف]?كم\s|مقدار|عدد|مده|وقت/.test(t))mask|=4096;
 if(/بعد |قبل |حتي |اول |اخر /.test(t))mask|=8192;
 if(/دليل|حجه/.test(t))mask|=16384;
 if(/نسي|ناسيا|عمد|جاهل|عذر|ضرر|خاف|مشقه/.test(t))mask|=32768;
 return mask;
}
function affinity(w,m){
 let v=(m&12) ? .55 : 0,common=(w&m)&0xf0ff;
 while(common){v+=.67;common&=common-1}
 const schools=w&3840;
 if(schools)v+=(schools&m)===schools?3.2:-1.8;
 return v;
}
export function relevance(p,text){
 return p.criteria==null?0:affinity(p.criteria,facets(plain(text)));
}
const cache=new WeakMap();
export async function fiqh(B,store,p,only){
 if(!store)return [];
 if(!cache.has(store)){
   const d=store.get('f43/dict.bin').then(b=>new Uint32Array(b));
   cache.set(store,d);d.catch(()=>cache.delete(store));
 }
 const dict=await cache.get(store);
 if(dict[0]!==0x46495131||dict[1]!==B.edition||dict.length%3)throw Error('Wrong fiqh edition');
 const lists=[];
 for(const word of p.all){
   if(junk.has(word)||word.length<3)continue;
   const k=key(word);
   let a=1,b=dict.length/3-1;
   while(a<=b){
     const mid=(a+b)>>>1,i=mid*3;
     if(dict[i]===k){
       const n=dict[i+2];if(n>12000||!n)throw Error('Invalid fiqh posting');
       lists.push({direct:p.terms.has(word),off:dict[i+1],n});break;
     }
     if(k<dict[i])b=mid-1;else a=mid+1;
   }
 }
 const sample=lists.sort((a,b)=>Number(b.direct)-Number(a.direct)||a.n-b.n).slice(0,6);
 const ranges=await Promise.all(sample.map(({off,n})=>store.range('f43/post.bin',off*8,n*8)));
 const scores=new Map();
 ranges.forEach((buf,i)=>{
   const {direct,n}=sample[i];
   if(buf.byteLength!==n*8)throw Error('Truncated fiqh posting');
   const v=new Uint32Array(buf),weight=(direct?1:.43)*Math.min(7,Math.log(1+dict[2]/n));
   for(let j=0;j<v.length;j+=2){
     const at=v[j],m=v[j+1],part=Math.floor(at/1e8);
     if(part>1||at%1e8>=B.parts[part].n)throw Error('Bad source pointer');
     scores.set(at,(scores.get(at)??affinity(p.criteria,m))+weight);
   }
 });
 const res=[],counts=new Map();
 for(const [at] of [...scores].sort((a,b)=>b[1]-a[1])){
   const {b}=B.book(at);
   if(only&&!only.has(b)||(counts.get(b)||0)>=2)continue;
   counts.set(b,(counts.get(b)||0)+1);res.push(at);
   if(res.length>=28)break;
 }
 return res;
}
