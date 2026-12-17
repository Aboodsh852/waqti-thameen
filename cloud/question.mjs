// One fair question for each ward, drawn from its pages and proven by them.
import {think} from './ask/think.mjs'
import {light,locate,tidy} from './ask/text.mjs'
const MODEL='@cf/google/gemma-4-26b-a4b-it'
const ASK=`أنت معلّم يختبر فهم القارئ لما قرأه اليوم من كتاب. اكتب ثلاثة أسئلة عن المعاني الكبرى في النص، لا عن الألفاظ ولا أرقام الصفحات ولا عنوان الكتاب ولا مؤلفه. لكل سؤال أربعة خيارات قصيرة متقاربة الطول، واحد منها صحيح يدل عليه النص دلالة صريحة، والثلاثة الأخرى خطأ لا تحتمل الصواب ولا يذكرها النص جوابًا ولو جزئيًا. اجعل السؤال مفهومًا وحده، ولا تقل: في النص، أو في الصفحة.
اكتب كل سؤال بهذه الصورة تمامًا، بلا مقدمة ولا خاتمة:
# السؤال
+ الخيار الصحيح
- خيار خطأ
- خيار خطأ
- خيار خطأ
> الجملة التي تدل على الجواب، منقولة حرفًا بحرف`
// the checker is not told the answer: it must find it, and find no other
const FAIR=`أنت قارئ دقيق. أمامك نص من كتاب، وسؤال عنه، وأربعة خيارات مرقّمة. اكتب أرقام كل الخيارات التي تصح جوابًا عن السؤال بحسب النص، ولو جوابًا جزئيًا. إن صح أكثر من خيار فاكتبها كلها، وإن لم يصح شيء فاكتب: لا شيء. اكتب الأرقام فقط، بلا شرح.`

export function readQuestions(t) {
  const out=[]; let cur=null
  for(const raw of t.split('\n')) {
    const l=raw.replace(/\*\*/g,'').trim(); let m
    if((m=/^#+\s*(?:[\d٠-٩]+[.)\-]\s*)?(.+)$/.exec(l))) out.push(cur={question:tidy(m[1]),right:'',wrong:[],quote:''})
    else if(!cur) continue
    else if((m=/^\+\s*(.+)$/.exec(l))) cur.right=tidy(m[1])
    else if((m=/^[-–•]\s*(.+)$/.exec(l))) cur.wrong.push(tidy(m[1]))
    else if((m=/^>+\s*(.+)$/.exec(l))) cur.quote=m[1].replace(/^[«"“”\s]+|[»"“”\s]+$/g,'')
    else if(l && !cur.right && /^(ال)?سؤال(\s+\S+)?[:：]?$/.test(cur.question)) cur.question=tidy(l)
  }
  return out.filter(q=>q.question&&q.right&&q.wrong.length>=3&&new Set([q.right,...q.wrong.slice(0,3)]).size===4)
}
const bare=h=>h.replace(/<(br|\/p|\/div)[^>]*>/gi,'\n').replace(/<[^>]+>/g,'').replace(/&nbsp;/g,' ').replace(/&quot;/g,'"').replace(/&amp;/g,'&').replace(/&[a-z#0-9]+;/gi,' ').replace(/[ \t]+/g,' ').trim()
// the same pages the app cuts a text file into (split in Reader.kt)
export function leaves(text) {
  const out=[]; let now=''
  for(const line of text.replace(/\r/g,'').split('\n').flatMap(l=>l.length>1400?l.match(/[\s\S]{1,1300}/g):[l])) {
    if(now.length+line.length>1500&&now.trim()) { out.push(now.trim()); now='' }
    now+=line+'\n'
  }
  if(now.trim()) out.push(now.trim())
  return out
}
async function pages(env,p,day) {
  const span=day.to-day.from+1, take=Math.min(span,7), picks=Array.from({length:take},(_,i)=>day.from+Math.floor((i+.5)*span/take))
  if(p.pdf_id.startsWith('sh-')) {
    const got=await Promise.all(picks.map(n=>fetch(`https://shamela.ws/ajax/pageContent/${p.pdf_id.slice(3)}/${n}`,{signal:AbortSignal.timeout(9000),headers:{'user-agent':'WaqtiThameen/2.0','x-requested-with':'XMLHttpRequest'}}).then(r=>r.ok?r.json():{}).then(j=>bare(j.nass||'')).catch(()=>'')))
    return got.filter(Boolean).map(t=>t.slice(0,2200)).join('\n\n').slice(0,9000)
  }
  if(p.pdf_id.startsWith('txt-')) {
    const o=await env.BUCKET.get('books/'+p.pdf_id); if(!o) return ''
    const all=leaves(await o.text()); return picks.map(n=>all[n-1]||'').join('\n\n').slice(0,9000)
  }
  return ''
}
function shuffled(q,quote) {
  const options=[q.right,...q.wrong.slice(0,3)]
  for(let i=3;i>0;i--) { const j=crypto.getRandomValues(new Uint32Array(1))[0]%(i+1); [options[i],options[j]]=[options[j],options[i]] }
  return {question:q.question,options,correct:options.indexOf(q.right),quote}
}
const digits=t=>[...new Set([...t.replace(/[٠-٩]/g,d=>'٠١٢٣٤٥٦٧٨٩'.indexOf(d)).matchAll(/[1-4]/g)].map(m=>+m[0]))]
const put=q=>`السؤال: ${q.question}\n${q.options.map((o,i)=>`${i+1}) ${o}`).join('\n')}`
const only=(q,t)=>{ const d=digits(t); return d.length===1&&d[0]===q.correct+1 }

export async function compose(env,p,day,images=[]) {
  if(!env.AI) return null
  if(images.length) { // a scanned book is read with the eyes: the admin's phone sends pictures of the ward
    const look=async(system,ask,max)=>{
      const d=await env.AI.run(MODEL,{messages:[{role:'system',content:system},{role:'user',content:[{type:'text',text:ask},...images.map(x=>({type:'image_url',image_url:{url:'data:image/jpeg;base64,'+x}}))]}],temperature:0,max_completion_tokens:max,chat_template_kwargs:{enable_thinking:false}})
      return d.choices?.[0]?.message?.content??d.response??''
    }
    for(const x of readQuestions(await look(ASK,`هذه صور صفحات من كتاب «${p.title}». اكتب الأسئلة.`,900))) {
      const q=shuffled(x,x.quote.slice(0,400)); if(only(q,await look(FAIR.replace('نص من كتاب','صور صفحات من كتاب'),put(q),16))) return q
    }
    return null
  }
  const text=await pages(env,p,day); if(text.length<120) return null
  for(let k=0;k<2;k++) {
    const raw=(await think(env,'write',ASK,`من كتاب «${p.title}»، ${p.author}:\n\n${light(text)}`,900)).text
    for(const x of readQuestions(raw)) {
      const hit=locate({text},x.quote); if(!hit) continue
      const q=shuffled(x,hit.text.length>320?hit.text.slice(0,320).replace(/\s+\S*$/,'')+'…':hit.text)
      if(only(q,(await think(env,'quick',FAIR,`النص:\n${light(text).slice(0,7000)}\n\n${put(q)}`,16)).text)) return q
    }
  }
  return null
}
