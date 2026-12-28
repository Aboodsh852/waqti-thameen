import {catalogue,combine} from './anchors.mjs';
import { query as quoteQuery, discover, voiceStore } from './echo.mjs';
import { Allowance, repairFormat, pairedReview, assess, assess60, result, recover } from './forty.mjs';
import { findBooks, topicOf } from './finder.mjs';
import { library } from './study.mjs';
import { demands } from './context.mjs';

export const revision='books40.10';
export const enabled=(env,r)=>env.FORTY==='1'&&r.mode==='ask';
export async function research(env,r,say,cost,{only=null,heavy='',passing=false}={}){
  const B=library(env).b;
  await B.open();
  const q=r.before?'السياق السابق «'+r.before+'»\nسؤال المتابعة '+r.q:r.q;
  if(!heavy&&!r.before&&quoteQuery(q)){
    const found=await discover(B,quoteQuery(q),{only,store:voiceStore(env,B)});
    return found||{none:true,free:true};
  }
  const parts=demands(r.q);
  const topic=topicOf(q),key={edition:B.edition,topic};
  const learn=!only&&!heavy&&!passing&&!r.before&&!r.own&&topic>=0&&env.BANK;
  const hints=learn?await learn('hints',key).catch(()=>[]):[];
  const trace={};say({t:'stage',s:'search',phrases:[]});
  let hits=await findBooks(env,q,{only,hints,trace});
  const check60=env.ANCHORS60==='1'&&env.REVIEW40!=='flash';
  if(check60&&!heavy&&!passing&&!r.before){
    const heading=catalogue(q);
    if(heading){
      const other=await findBooks(env,heading,{only,link:false,wide:true}).catch(()=>[]);
      hits=combine(q,[hits,other]);
    }
  }
  if(!hits.length&&env.EXTRA_REVIEW!=='1'&&!check60)return {none:true};
  say({t:'stage',s:'read',pages:trace.matched,books:B.count,list:hits.map(({x,title,author})=>({b:x.b,p:x.p,title,author}))});
  const budget=new Allowance(env.AI,cost,check60?60:env.EXTRA_REVIEW==='1'?50:40),name=env.REVIEW40==='flash'?'flash':'gemma';
  say({t:'stage',s:'check'});
  if(check60)trace.checks=[];
  let best=check60?await assess60(q,hits,budget,{parts,heavy,passing,trace},()=>findBooks(env,q,{only,hints,wide:true,link:false})):await assess(q,hits,budget,name,{parts,heavy,passing});
  let answer=result(q,hits,best.ranked,best.verdict,{parts,heavy,passing});
  if(!check60&&name==='gemma'&&!heavy&&!passing&&answer.level!=='sure'){
    const more=await recover(q,hits,budget,parts,()=>findBooks(env,q,{only,hints,wide:true,link:false}));
    if(more){
      answer=more.answer;
      best={...more,reviews:best.reviews+1};
    }
  }
  if(check60&&!heavy&&!passing&&!r.before&&answer.level!=='sure'&&env.REPAIR60==='1'){
    const repaired=await repairFormat(q,hits,budget,parts,trace.checks);
    if(repaired){
      const {h,v}=repaired;
      const candidate=result(q,hits,[h],v,{parts,heavy,passing});
      if(candidate.level==='sure'){
        trace.checks.push({at:h.x.at,state:'full',support:v.confirmation,repair:true});
        answer=candidate;best={...best,ranked:[h],verdict:v};
      }
    }
  }
  let corroboration;
  if(check60&&!heavy&&!passing&&answer.level==='near'&&best.ranked[0]&&env.PAIRED60==='1'){
    const pair=await pairedReview(q,best.ranked[0],hits,budget,parts);
    if(pair){
      const [first,other]=pair;
      const checked=result(q,hits,[first.h,other.h],first.v,{parts,heavy,passing});
      if(checked.level==='sure'){
        answer=checked;
        best={...best,ranked:[first.h,other.h],verdict:first.v};
        corroboration={book:other.h.x.b,indices:other.v.indices,confirmation:other.v.confirmation,
          ranges:other.v.indices.map(i=>other.v.spans[i-1]),segments:other.h.unit.segments.map(({at,p,start,end})=>({at,p,start,end}))};
      }
    }
  }
  const reviews=name==='gemma'?budget.calls.filter(c=>c.name==='gemma').length:best.reviews;
  cost.finder={...trace,extra:!!budget.finalCall,attempts:budget.calls,second:reviews>1,reviews,why:budget.stopped?'service':!best.ranked.length?'context':!best.verdict?'unverified':answer.level};
  if(check60&&answer.level==='sure'&&best.verdict?.indices){
    const {indices,spans,confirmation}=best.verdict;
    cost.finder.evidence={corroboration,indices,ranges:indices.map(i=>spans[i-1]),
      context:indices.map(i=>({start:spans[Math.max(0,i-2)].start,end:spans[Math.min(i,spans.length-1)].end})),
      segments:best.ranked[0].unit.segments.map(({at,p,start,end})=>({at,p,start,end})),confirmation};
  }
  if(learn&&!trace.checks?.some(x=>x.repair)&&!corroboration&&answer.level==='sure'&&!answer.split&&best.ranked[0]?.vote>=.9)
    cost.hint={...key,at:best.ranked[0].x.at};
  return answer;
}
