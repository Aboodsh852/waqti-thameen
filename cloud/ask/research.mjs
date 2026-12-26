import { query as quoteQuery, discover, voiceStore } from './echo.mjs';
import { Allowance, assess, result, recover } from './forty.mjs';
import { findBooks, topicOf } from './finder.mjs';
import { library } from './study.mjs';
import { demands } from './context.mjs';

export const revision='books40.3';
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
  const hits=await findBooks(env,q,{only,hints,trace});
  if(!hits.length&&env.EXTRA_REVIEW!=='1')return {none:true};
  say({t:'stage',s:'read',pages:trace.matched,books:B.count,list:hits.map(({x,title,author})=>({b:x.b,p:x.p,title,author}))});
  const budget=new Allowance(env.AI,cost,env.EXTRA_REVIEW==='1'?50:40),name=env.REVIEW40==='flash'?'flash':'gemma';
  say({t:'stage',s:'check'});
  let best=await assess(q,hits,budget,name,{parts,heavy,passing});
  let answer=result(q,hits,best.ranked,best.verdict,{parts,heavy,passing});
  if(name==='gemma'&&!heavy&&!passing&&answer.level!=='sure'){
    const more=await recover(q,hits,budget,parts,()=>findBooks(env,q,{only,hints,wide:true,link:false}));
    if(more){
      answer=more.answer;
      best={...more,reviews:best.reviews+1};
    }
  }
  const reviews=name==='gemma'?budget.calls.filter(c=>c.name==='gemma').length:best.reviews;
  cost.finder={...trace,extra:!!budget.finalCall,attempts:budget.calls,second:reviews>1,reviews,why:budget.stopped?'service':!best.ranked.length?'context':!best.verdict?'unverified':answer.level};
  if(learn&&answer.level==='sure'&&!answer.split&&best.ranked[0]?.vote>=.9)
    cost.hint={...key,at:best.ranked[0].x.at};
  return answer;
}
