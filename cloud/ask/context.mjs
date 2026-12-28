import { plain, words } from './shelf.mjs';

// Question boundaries do not cut the scenario: the whole question accompanies every check.
const START = /(?:^|[\s،؛:])(?:[وف])?(?=(?:هل|أين|اين|كيف|متى|كم|لماذا|ماذا|أيّ?هما|ما (?:حكم|معنى|سبب|الفرق|صحة|صفة|هي|هو)|من (?:هو|هي|قال)|(?:ما|من) الذي)\s)/gu;
export function demands(q) {
  const out = [];
  for (let piece of q.trim().replace(/\s+/g,' ').split(/[؟?]+/)) {
    piece = piece.trim();
    if (!piece) continue;
    const cuts = [...piece.matchAll(START)].map(m => m.index + m[0].length);
    if (!cuts.length) {
      if (/^(?:[وف]?(?:ما|أي|من|أ|كيف)|لماذا)/.test(piece)) out.push(piece);
      continue;
    }
    for (let i=0; i<cuts.length; i++) {
      const t = piece.slice(cuts[i],cuts[i+1]).replace(/[\s،؛]+[وف]$/,'').trim();
      // Coordinated requests that omit a second interrogative.
      for (const s of t.split(/\s+و(?=الاحتفاظ |استعارت|تجديده |إعادته |الجمع |القصر |القضاء |الكفارة |كم |ما مد|عن الجارية|عن الجاريه|مدة |ما موضع |ما شروط )/)) {
        if(s.length>=4) out.push(s);
      }
    }
  }
  return out.length>1?out:[q.trim()];
}

const JOIN = /^(?:[وف]?(?:الا|لكن|انما|بشرط|بخلاف|يستثني|استثني|اما|غير ان|ما لم|هذا اذا|ذلك اذا|هذا ان|بيد ان|الجواب|جوابه|قلنا|اجيب|الصحيح|الراجح|القول الثاني|بل|حينئذ|والا))(?:[\s،:.]|$)/;
const OBJECT = /(?:^|\s)(?:ف?ان قيل|ف?لو قيل|اعترض|قال المعترض)(?:[\s:،]|$)/;
const REPLY = /(?:^|\s)(?:[وف]?(?:قلنا|اجيب|الجواب|جوابه|قلت|اجبنا|نقول))(?:[\s:،]|$)/;
export const depends = t => JOIN.test(plain(t.trim()));
const stop = /[.؟!]["»)\]﴾\s]*$/;
const short = t => /^(?:لا|نعم|بلي|كلا|لا يجوز|لا يصح|لم يصح|فيه خلاف)[.؟!،\s]*$/.test(plain(t));
export function carry(lines, limit) {
  let size=0, i=0;
  for(;i<lines.length;i++) {
    if(size>limit) break;
    size+=lines[i].length;
  }
  // Look ahead for a condition even if a parenthesis lies between it and the hit.
  let until=i;
  for(let j=i;j<lines.length && j<i+12;j++){
    if(depends(lines[j])||short(lines[j])||lines.cont.has(j))until=j+1;
  }
  if(until<lines.length)lines.length=until;
  for(const k of lines.cont)if(k>=until)lines.cont.delete(k);
  return lines;
}

// A quote is an exact, contiguous source interval. Page breaks are recorded, not guessed.
export function contextAt(rows,at,terms,limit=1200,edges={}) {
  const center=rows.find(x=>x.at===at);
  if(!center)return null;
  const same=x=>x&&x.b===center.b&&x.head===center.head;
  const by=new Map(rows.map(x=>[x.at,x]));
  let lo=at,hi=at;
  while(same(by.get(lo-1)))lo--;
  while(same(by.get(hi+1)))hi++;
  const seq=[];
  for(let i=lo;i<=hi;i++) {
    const x=by.get(i);
    for(const m of x.text.matchAll(/[^.؟!\n]+[.؟!]*|[.؟!]+/g)) {
      const s=m[0].trim();
      if(s)seq.push({x,s,offset:m.index+m[0].indexOf(s)});
    }
  }
  const hits=t=>new Set(words(t).filter(w=>terms.has(w))).size;
  const plan=edges.plan;
  let a=-1,b=-1,best=-Infinity;
  seq.forEach(({s,x},i)=>{ if(x.at!==at)return;
    const score=plan?new Set(words(s).filter(w=>plan.terms.has(w))).size+
      .24*hits(s)+.58*plan.intent.score(s)+.22*hits(seq[i+1]?.s||''):hits(s);
    if(score>best){best=score;a=b=i;} });
  if(a<0)return null;
  const text=()=>seq.slice(a,b+1).map(t=>t.s).join(' ');
  const needLeft=()=>depends(seq[a].s)||short(seq[a].s)||REPLY.test(plain(seq[a].s))||a>0&&(!stop.test(seq[a-1].s)||OBJECT.test(plain(seq[a-1].s)));
  while(a>0&&needLeft()&&text().length<limit)a--;
  if(a&&!/^(?:[أا]ولا|ثانيا|ثالثا|ال(?:مسألة|مطلب|باب|فصل)|[٠-٩0-9]+[ .-])/.test(seq[a].s)&&seq[a-1].x.at===at&&seq[a-1].s.length<190&&!depends(seq[a-1].s)&&!REPLY.test(plain(seq[a-1].s))&&text().length<500)a--;
  while(b+1<seq.length&&text().length<=limit){
    const prev=seq[b].s,next=seq[b+1].s,t=plain(text());
    const contrast=plan?.intent.compare&&text().length<850&&
      /^(?:و?ذهب|و?اجاز|و?منع|وقال|و?ثانيا|و?الثاني|و?القول|و?اختلف|اما |فاما |واختلف|واجمع|و?الفرق|و?روي|و?عند )/.test(plain(next));
    if(contrast||!stop.test(prev)||depends(next)||short(next)||/[؟]$/.test(prev)||OBJECT.test(t)&&!REPLY.test(t)||b===a&&prev.length<80||
       text().length<430&&text().length+next.length<740&&
       !/^(?:باب |فصل |مسألة |[٠-٩0-9]+[ -])/.test(next)&&
       (/^(?:و?يشترط|و?شرطه|و?معناه|و?صورته|و?حكمه|و?الدليل|و?المراد|و?ذلك ان|و?معني ذلك|ف?عليه|و?يجب عليه|ف?له ان|و?لا يجوز|و?هذا اذا|و?هو ان|و?هي ان)\s/.test(plain(next))||hits(next)>=2&&hits(prev)>=1))b++;
    else break;
  }
  const quote=text(),t=plain(quote),first=seq[a],last=seq[b];
  const numbered = /(?:شروط|حالات|اقسام|طرق|اوجه|انواع|امور|اركان|اقوال).{0,14}(?:ثلاث|اربع|خمس|ست|سبع|ثمان|تسع|عشر)|(?:ثلاث|اربع|خمس|ست|سبع|ثمان|تسع|عشر)\S* (?:شروط|حالات|اقسام|طرق|اوجه|انواع|امور|اركان|اقوال)/.test(t);
  const open=numbered||needLeft()||!stop.test(last.s)||/[؟]$/.test(last.s)||OBJECT.test(t)&&!REPLY.test(t)||
    (quote.split('«').length!==quote.split('»').length)||(quote.includes('…'))||
    (a===0&&lo===edges.left)||(b===seq.length-1&&hi===edges.right);
  // Reconstruct from source slices so no punctuation or internal text disappears.
  const segments=[];
  for(let i=first.x.at;i<=last.x.at;i++){
    const x=by.get(i),start=i===first.x.at?first.offset:0,end=i===last.x.at?last.offset+last.s.length:x.text.length;
    segments.push({at:i,p:x.p,start,end,text:x.text.slice(start,end)});
  }
  const exact=segments.map(y=>y.text).join(' ');
  return {start:first.x,end:last.x,segments,quote:exact,complete:!open&&exact.length<=limit&&exact.length>=15};
}
export async function context(B,x,terms,plan) {
  const span=B.span(x.b),from=Math.max(span.at,x.at-2),end=Math.min(span.at+span.n,x.at+3);
  const rows=await B.raw(from,end-from);
  if(rows.length!==end-from)return null;
  return contextAt(rows,x.at,terms,1200,{plan,left:from>span.at?from:-1,right:end<span.at+span.n?end-1:-1});
}
