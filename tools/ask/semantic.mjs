// Offline research. All library texts and model files stay outside the repository.
import fs from 'node:fs';
import path from 'node:path';
import {spawnSync} from 'node:child_process';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {readings} from '../../cloud/ask/readings.mjs';
import {local} from './local.mjs';
import {excluded,ready} from '../../cloud/ask/ready.mjs';
import {desk} from '../../cloud/ask/facts.mjs';
import {library} from '../../cloud/ask/study.mjs';
import {DICT,bare,skin} from '../../cloud/ask/lexicon.mjs';
import {tokens,one,verify,person} from '../../cloud/ask/sayings.mjs';

const norm=s=>tokens(s).map(one).join(' ');
const definition=t=>t.split('"')[0].replace(/^[^:]+:/,'').trim();
const load=file=>JSON.parse(fs.readFileSync(file,'utf8'));
const family=s=>norm(s.split(/ [-–=]/)[0]).split(' ').filter(t=>!['في','من','و'].includes(t)).join(' ');

export async function exportSenses(X){
  await X.open();
  const docs=[];
  for(let start=0;start<X.n;start+=480){
    const batch=Array.from({length:Math.min(480,X.n-start)},(_,i)=>start+i);
    for(const e of (await X.read(batch)).values()){
      if(e.b!==29511)continue;
      const w=bare(e.h.split(/[ /]/)[0]).replace(/[٠-٩]/g,'');
      if(!w)continue;
      for(const [k,t] of e.s.entries()){
        const clean=definition(t);
        if(clean.length<3||/^(\(?انظر|مصدر|اسم فاعل|اسم مفعول|صفة مشبهة)/.test(bare(clean)))continue;
        docs.push({id:docs.length,i:e.i,k,b:e.b,p:e.p,w,t:bare(clean).slice(0,152)});
      }
    }
  }
  return docs;
}

// Search explicit dictionary subentries before ranking isolated senses.
// Never use quoted examples or match across a sentence boundary.
export async function expression(X,word,context){
  await X.open();
  const lemma=bare(word).trim();
  if(!/^[ء-ي]{2,}$/.test(lemma))return null;
  const words=s=>bare(s).match(/[ء-ي]+/g)||[];
  const sentences=bare(context).split(/[.؟!،؛:…\n]+/).map(words);
  const ids=[...new Set([skin(lemma),bare(lemma)].flatMap(w=>X.under(w)))];
  if(!ids.length||ids.length>120)return null;
  const matches=new Map();
  const filler=/^(?:فلان|فلانا|الشيء|شيء|كان|من|في|عن|إلى|الى|على|هذا|هذه|التي|الذي|بها|به|ثم|غير|ما|كل|لا|لم|إن|أن|قد|إذا|عند|بين|ذلك|فيه|له|عليه|هو|هي)$/;
  for(const [i,e] of await X.read(ids)){
    if(e.b!==29511||bare(e.h.split(/[ /]/)[0]).replace(/[٠-٩]/g,'')!==lemma)continue;
    for(const [k,line] of e.s.entries()){
      const entry=line.split('"')[0].trim(), cut=entry.indexOf(':');
      if(cut<=0||entry.length-cut<6)continue;
      for(const phrase of entry.slice(0,cut).split(/[/؛،]/)){
        if(/[()…]/.test(phrase))continue;
        const a=words(phrase);
        if(a.length<2||a.length>6||!a.some(w=>w===lemma||w==='ال'+lemma))continue;
        if(!a.some(w=>w.length>=3 && w!==lemma && w!=='ال'+lemma && !filler.test(w)))continue;
        const found=sentences.some(s=>s.some((t,j)=>a.every((w,l)=>w===s[j+l])));
        if(!found)continue;
        const id=i+'/'+k,old=matches.get(id);
        if(!old||old.n<a.length)matches.set(id,{n:a.length,i,k,word:e.h,definition:entry,book:DICT[e.b][0],b:e.b,p:e.p,at:e.at});
      }
    }
  }
  const [a,b]=[...matches.values()].sort((a,b)=>b.n-a.n);
  return a&&a.n!==b?.n?a:null;
}

// Shared domains relate context words to definition vocabulary. No stored
// queries or sense IDs. Ignore the target itself on both sides.
const fields=`طب طبي تطعيم لقاح حقنة محقن دواء طبيب أطباء مريض مرض دواء علاج عالج مستشفى جراح جراحة جراحي جراحية تشخيص فحص عيادة مرضى ممرضة أدوية حمى شفاء أعراض
شر تشريح جسد جسم عضو أنسجة عظم عظام عضلة أسنان ضرس فك فم مضغ لثة شريان دم قلب ينبض دقات نبض صدر تنفس أصيب كسر جبيرة جرح ألم يؤلم وجع رجل ساق مشي يمشي ركبة قدم جلد لحم
نت نبات شجر شجرة أشجار غصن أغصان زهرة ورد زهر ثمار ثمرة زرع زراعة بذر بذور محصول ساق خضراء أخضر حديقة مزرعة نخل نخلة قمح جذع جذور أوراق
حن حيوان حيوانات طائر طير طيور جناح ريش يطير عش بيض منقار
بحر بحار محيط موج أمواج شاطئ سفينة سفن قارب مركب بحار سباحة سباح ميناء إبحار غرق غرقت غرقى أبحر شراع
نهر ماء جريان مياه مجرى سيل فيضان ضفة جدول عذب بئر ينبوع يسقي ري صب شرب
فك فلك فلكي سماء نجوم سماوي كواكب كوكب شمس قمر منجم ضوء يضيء لامع مضيء ليلا غروب هلال
عر شعر شاعر شعراء شعري قصيدة قصائد نظم قافية وزن شطر شطرين موزون أبيات عروض روي
دب أدب أدبي رواية روائي قصة قصص حبكة مسرح مسرحية أحداث كاتب بطل شخصيات نقد مؤلف
لغة لسان نطق كلام تكلم تحدث ترجمة مترجم لغوي لهجة عربي عربية فصيح لفظ معنى
نح نحو نحوي قواعد إعراب رفع نصب جر مرفوع منصوب مجرور فعل فاعل مبتدأ خبر جملة اسم ضمير
كتابة كتب يكتب حروف هجاء قلم حبر ورق خط كاتب ناسخ طباعة مطبوع رسم خطاط مخطوط
كتاب فصل فصول باب أبواب مؤلف صنف قسم مصنف فهرس صفحة صفحات مجلد بحث موضوع مباحث عنوان
مدرسة معلم تلميذ تلاميذ درس طالب جامعة طلاب أستاذ درس دروس امتحان اختبار تعليم مقرر علم دراسة صف تدريس
جب حساب حسابية حسابي جمع طرح ضرب قسمة أعداد عدد رقم أرقام رياضيات رياضي معادلة جبر ناتج كسر
هس هندسة هندسي مستقيم نقطتين دائرة مثلث قياس زاوية طول عرض رسم مسطرة مساحة ضلع منحنى
مال نقود نقد مبلغ رصيد مصرف مصرفي بنك قرض حساب دين دينار درهم ثمن دفع دائن مدين سدد نقدية إيداع راتب أجر
قص تجارة تاجر تجاري ربح خسارة بيع باع اشترى شراء سوق متجر بضاعة سلعة سلع شركة أسهم استثمار
قن قانون قانوني محكمة حكم محام قاض قاضي قضاء دعوى قضية متهم جريمة عقوبة سجن محاكمة عدالة تشريع مشرع
عقد اتفاق معاهدة طرفين طرفان التزام وقع توقيع وثيقة سند مكتوب شرط بند عهد إيجار
عسك جندي جنود جيش عسكري جيوش قوات حرب قتال معركة عدو أعداء هجوم دفاع سلاح بندقية رصاص قذيفة
سي سياسة سياسي دولة حكومة وزير رئيس ملك سلطان سلطة حكم حاكم بلاد إدارة مجلس شعب انتخابات حزب
رض رياضة رياضي لاعب فريق مباراة ملعب هدف سباق فاز كرة فوز بطولة مدرب خسارة ألعاب
سق موسيقى موسيقي عزف يعزف عود وتر أوتار لحن أغنية غناء صوت ألحان إيقاع آلة
حركة دوران انتقال يدور ينتقل تحرك مسار سرعة كواكب متحرك سير مشى
حس حاسوب حواسيب كمبيوتر برامج برنامج بيانات معلومات إنترنت شبكة إلكتروني موقع رقمي حاسب ملف تطبيق
كهرباء كهربائي تيار بطارية سلك مصباح طاقة شحنة مولد ضوء
سير قيادة سائق سيارة طريق سير مرور مركبة قطار عجلة سرعة محطة محرك قيادة
بناء مبنى منزل دار بيت مسكن سكن غرفة جدار حائط سقف مدخل طابق عمارة بنى باب نافذة
زمن زمان وقت دهر عام سنة سنوات قديم قرون عصر تاريخ ماض مضى تاريخي عهد قدم
دين فقه فقهي شرع شرعي عبادة صلاة صوم زكاة حج مسلم مسجد إمام ركعة فريضة وضوء صيام
حديث رواية سند إسناد راو راوي ثقة صحيح ضعيف محدث رواة روى
أسرة عائلة زوج زوجة زواج طلاق طلق زوجه ولد والد أم أب ابن بنت أبناء أخ أخت نسب
صحافة صحفي صحيفة خبر أخبار جريدة نشر مجلة يومية صحف إعلام
ممثل تمثيل فيلم أفلام سينما شهرة مشهور جمهور فنان تصوير مسرح
ذهب فضة لؤلؤ خرز حلي حلى زينة قلادة عنق جيد ألماس خاتم جوهر
صيد صائد صياد سمك أسماك شبكة يصطاد فريسة فخ
وزن ميزان ثقل كفة كيلو غرام يزن بقال كيل مقدار
رأي فكر فكري مذهب اعتقاد اتجاه نظرية فلسفة عقل رأي مبدأ`.split('\n').map(line=>new Set(line.split(' ').map(skin)));
const parts=s=>(bare(s).match(/[ء-ي]+/g)||[]).map(skin);
function cues(words,lemma){
  const set=new Set();
  for(const token of words){
    const t=token.replace(/^[وفبك]?ال(?=.{3})|^لل(?=.{3})/,'');
    if(t.length<3||t===lemma||/^(هذا|هذه|ذلك|كان|غير|الذي|التي|علي|الي|بعد|قبل|منه|عند|بين|شيء|شخص|احد|مثل|فيه|كما|فقد|اذا|وهو|بها|وهي)$/.test(t))continue;
    set.add(t);
    for(const stem of [t.replace(/(?:هما|ها|هم|نا|ه|ا)$/,''),t.replace(/^[وفب]/,'')]){
      if(stem.length>=3&&stem!==lemma)set.add(stem);
    }
  }
  return set;
}
function fieldScore(context,lemma){
  const q=cues(parts(context),lemma);
  const active=fields.map(f=>[f,[...q].filter(t=>f.has(t)).length]).filter(([,n])=>n);
  return definition=>{
    const terms=cues(parts(definition),lemma);
    const overlap=[...terms].filter(t=>q.has(t)).length;
    const tag=definition.match(/^\(([^)]+)\)/)?.[1];
    let strength=0;
    for(const [field,n] of active){
      const hits=[...terms].filter(t=>field.has(t)).length;
      const marked=tag&&field.has(skin(tag));
      if(hits||marked)strength=Math.max(strength,1.7+Math.min(n,3)*1.3+Math.min(3,hits)*.85+(marked?2:0));
    }
    return strength+Math.min(overlap,2)*3;
  };
}


// Keep an unrelated fixed expression from silently specializing a bare lemma.
export function rankEntries(rows,word,context){
  const lemma=skin(word),normalize=s=>skin(s).replace(/^(?:[وفب]?ال|لل)(?=.{2})/,'');
  const tokens=bare(context).match(/[ء-ي]+/g)||[];
  const forms=tokens.map(normalize),i=forms.findIndex(t=>t===lemma||t===lemma+"ا"||t===lemma+"ه"||t===lemma+"ها"||t==="ب"+lemma||t==="ب"+lemma+"ه");
  const score=fieldScore(context,lemma);
  const article=i>=0&&/^[وفب]?ال/.test(skin(tokens[i]));
  const noun=article||i>0&&/^(من|الي|في|هذا|هذه|كان|عن|علي|كل|بين|عند|بعد|قبل)$/.test(skin(tokens[i-1]));
  const verbForm=h=>/ ي[^ ]+[، ]/.test(bare(h))&&!h.includes('(ج ');
  const misc=/^(?:والمفعول|والمؤنث|والمصدر|والجمع|والنسب|مؤنث|اسم مؤنث|لغة غير فصيحة|مصدر|اسم فاعل|صيغة مبالغة|جمع |انظر )/;
  return rows.map((row,j)=>{
    const raw=bare(row.definition),a=raw.split(':');
    const verb=verbForm(row.word);
    const label=/^(اسم آلة|اسم مكان|اسم زمان|مصدر صناعي|مصدر ميمي|اسم هيئة|صفة مشبهة) من /.test(raw)&&a.length>1;
    let penalty=!label&&misc.test(raw)?20:0;
    if(verb&&noun)penalty+=10;
    if(verb&&i>0&&forms[i]===lemma+"ا")penalty+=5;
    if(!verb&&i===0&&forms[1]&&/^(ب|ل|علي|الي|عن|في|من)$/.test(forms[1]))penalty+=2;
    if(verb&&i>0)penalty+=4;
    if(a.length>1&&!label){
      const first=(a[0].match(/[ء-ي]+/g)||[]).map(normalize);
      const modifiers=first.filter(w=>w!==lemma&&w.length>=3&&!/^(شخص|فلان|شيء|غيره|شي|شيءا|فلانا|فيه|الي|علي)$/.test(w));
      if(modifiers.length&&!modifiers.some(w=>forms.includes(w)||forms.includes("ل"+w)||forms.includes("ب"+w)))penalty+=verb?3:18;
    }
    if(verb&&i===0&&!article&&forms.length>2&&skin(tokens[1]).startsWith("ال"))penalty-=2;
    // A matching frame (including a preposition) can support a ranking,
    // but never triggers the direct-expression verdict on its own.
    const frame=a.length>1&&!label?a[0].split(/[/؛،]/).some(s=>{
      const span=bare(s).match(/[ء-ي]+/g)||[];
      return span.length>=2&&span.includes(bare(word))&&tokens.some((_,n)=>span.every((w,k)=>w===tokens[n+k]));
    }):false;
    const evidence=score(a.at(-1).trim());
    const cost=j<3?j:2+1.25*Math.log2(j-1);
    return {row,score:cost+penalty-evidence-(frame?5:0)};

  }).sort((a,b)=>a.score-b.score).map(x=>x.row);
}
export async function reopenSenses(X,rows,word){
  await X.open();
  const entries=await X.read([...new Set(rows.map(r=>r.i))]);
  return rows.flatMap(r=>{
    const e=entries.get(r.i);
    if(!e||e.b!==r.b||e.p!==r.p||!e.s[r.k]||skin(r.w)!==skin(word))return [];
    const text=definition(e.s[r.k]);
    if(bare(text).slice(0,152)!==r.t)return [];
    const full=e.s[r.k].split('"')[0].trim();
    return [{word:e.h,definition:full,book:DICT[e.b][0],b:e.b,p:e.p,at:e.at}];
  });
}

// A fragment may lead to a longer reading. Never call the fragment a quotation.
export function matchesFragment(fragment,text){
  const needle=tokens(fragment),hay=tokens(text);
  if(needle.length<4||needle.length>hay.length)return false;
  let j=0;
  // Even in a fragment, omitted negations, conditions, quantifiers, and
  // numerals can reverse the point. Such hits are reading leads only.
  if(/[0-9٠-٩]/.test(fragment+text))return false;
  const protectedWord=/^[وف]?(لا|لم|لن|ما|ليس|ليست|غير|بلا|دون|الا|انما|ان|اذا|حتي|لو|لولا|كل|بعض|جميع|ابدا|قط|احد|قبل|بعد|منع|حرم|يجب|يجوز|او|لكن|بل|عشره|واحد|اثنان|ثلاثه)$/;
  for(const w of hay){
    if(w===needle[j])j++;
    else if(protectedWord.test(w))return false;
  }
  return j===needle.length;
}

export function attest(result,text){
  if(result.verdict!=='who'||!result.name||result.name==='النبي ﷺ')return [];
  const by=person(result.name);
  if(!by||by.loose)return [];
  const titles=new Set(),books=new Set(),out=[];
  const needle=' '+norm(text)+' ';
  for(const cite of [result.from,...(result.points||[]).flatMap(p=>p.cites||[])]){
    if(!cite?.b||!cite.p||!cite.quote||!cite.title)continue;
    const line=' '+norm(cite.quote)+' ',at=line.indexOf(needle);
    if(at<0)continue;
    const lead=' '+line.slice(0,at).trim().split(' ').slice(-10).join(' ')
      .replace(/ (?:رحمه الله(?: تعالي)?|رضي الله(?: تعالي)? عنه[ا]?|تعالي)$/,'');
    // Never count a negated or disputed reporting formula itself as evidence.
    const affirmative=formula=>{
      if(!lead.endsWith(' '+formula))return false;
      const prefix=lead.slice(0,-formula.length-1);
      // Relative ما in "على ما قال" introduces a report. A preceding
      // alternative such as "أم لا" belongs to the previous clause.
      if(/^([وف]?قالت?) /.test(formula)&&/(?:^| )(?:علي ما|منها ما|اكثر ما|اقل ما|ام لا|لا غير|والا فلا)$/.test(prefix))return true;
      return !/(?:^| )[وف]?(?:لم|لن|لا|ليس|ما|غير|دون|انكر|نفي|كذب|باطل|ضعف|زعم|لا يصح|لم يصح|لا يثبت|لم يثبت|ليس بصحيح|لا اظن|لم اسمع|ما ثبت|ما صح)$/.test(prefix);
    };
    const direct=by.keys.some(k=>['قال','قالت','يقول','انشد','كتب','قول'].some(v=>
        ['','ف','و'].some(p=>affirmative(p+v+' '+k)))||
      ['عن','وعن','ان','وان','فان'].some(p=>[' قال',' انه قال',' قالت',' انها قالت'].some(v=>affirmative(p+' '+k+v)))||
      ['سمعت','وسمعت','كان','وكان','فكان'].some(p=>[' يقول',' تقول'].some(v=>affirmative(p+' '+k+v))));
    const title=family(cite.title);
    if(!direct||!title||titles.has(title)||books.has(cite.b))continue;
    titles.add(title);books.add(cite.b);out.push(cite);
  }
  return out.length>=2?out:[];
}

export async function verifyReading(B,row,locations){
  // Positions only narrow the scan. verify reads the actual pages, checks
  // attribution, disagreements, exclusions and duplicate editions again.
  const view=Object.create(B);
  view.counts=async words=>words.map(()=>0);
  view.look=async()=>new Map();
  view.commonPages=null;
  const result=await verify(view,{ask:'who',text:row.t},{
    cite:(x,quote)=>({b:x.b,p:x.p,title:x.title,quote}),
    links:async t=>t===row.t ? locations : []
  });
  const evidence=attest(result,row.t);
  return {name:evidence.length?result.name:'',evidence};
}

// A typed ellipsis marks a gap, never permission to invent its contents.
export function gapKey(text){
  const parts=text.split(/…|\.{3,}/);
  if(parts.length!==2)return '';
  const [a,b]=parts.map(tokens);
  if(a.length<3||b.length<3)return '';
  return a.join(' ')+' * '+b.join(' ');
}

// On unseen gaps, use the local inverted index with the two visible
// fragments only. Hits identify candidate pages, never a speaker.
// Three-word postings for unseen gaps. The short key only narrows the
// search. A different edition, header or posting width invalidates it.
export function prefixPages(file,edition,key){
  if(!file||!fs.existsSync(file))return [];
  const terms=key.split(' * ')[0].split(' ');
  if(terms.length<3)return [];
  let hash=1;
  for(const w of terms.slice(0,3)){
    let v=0;
    for(const ch of w)v=(Math.imul(v,31)+ch.charCodeAt(0))|0;
    hash=(Math.imul(hash,31)+v)>>>0;
  }
  const fd=fs.openSync(file,'r');
  try{
    const offset=8+4097*4;
    function read(n,pos){
      const b=Buffer.alloc(n);
      if(fs.readSync(fd,b,0,n,pos)!==n)throw Error('Incomplete quote prefix index');
      return b;
    }
    const head=read(offset,0);
    if(head.readUInt32BE()!==0x51544c33||head.readUInt32BE(4)!==edition||
      offset+8*head.readUInt32BE(offset-4)!==fs.fstatSync(fd).size)throw Error('Wrong quote prefix index');
    const k=8+4*(hash>>>20);
    const start=head.readUInt32BE(k),count=head.readUInt32BE(k+4)-start;
    if(count<0||start+count>head.readUInt32BE(offset-4))throw Error('Invalid prefix directory');
    let low=start,high=start+count;
    while(low<high){
      const mid=low+Math.floor((high-low)/2);
      if(read(4,offset+8*mid).readUInt32BE()<hash)low=mid+1;
      else high=mid;
    }
    const block=read(8*Math.min(769,start+count-low),offset+8*low),out=[];
    for(let j=0;j<block.length&&block.readUInt32BE(j)===hash;j+=8)out.push(block.readUInt32BE(j+4));
    return out;
  }finally{fs.closeSync(fd);}
}

export async function lookupGap(B,key,query,file){
  if(!key||gapKey(query)!==key)return [];
  const visible=query.split(/…|\.{3,}/);
  const pages=B.commonPages?await B.commonPages(visible,96):[];
  const prefix=prefixPages(file,B.edition,key);
  const ids=[...new Set([...pages,...prefix])];
  if(ids.length<=96)return ids;
  if(ids.length>768)return pages;
  const [a,b]=key.split(' * ');
  const selected=[];
  for(let i=0;i<ids.length;i+=64){
    for(const p of await B.read(ids.slice(i,i+64))){
      const line=' '+tokens(p.text+' '+(p.after?.text||'')).join(' ')+' ';
      if(line.includes(' '+a+' ')&&line.includes(' '+b+' '))selected.push(p.at);
    }
  }
  return selected;
}


async function gapEvidence(B,key,ids){
  const halves=key.split(' * ');
  if(halves.length!==2||ids.length>96||!ids.length)return null;
  const [left,right]=halves.map(tokens);
  if(left.length<3||right.length<3)return null;
  const pages=await B.read([...new Set(ids)]);
  if(!pages.length)return null;
  const choices=new Map();
  for(const page of pages){
    const info=B.about(page.b);
    if(ready(page)||excluded(info.title+' '+info.author+' '+page.text))continue;
    const original=page.text+(page.after?' '+page.after.text:'');
    const entries=[];
    for(const m of original.matchAll(/[ء-ي\u064b-\u065f\u0670\u0640]+/g)){
      const t=tokens(m[0])[0];
      if(t)entries.push({t,a:m.index,z:m.index+m[0].length});
    }
    for(let i=0;i<entries.length;i++){
      if(entries[i].a>=page.text.length||entries[i].t!==left[0]||!left.every((t,k)=>entries[i+k]?.t===t))continue;
      for(let n=1;n<=3;n++){
        const j=i+left.length+n;
        if(!right.every((t,k)=>entries[j+k]?.t===t))continue;
        const phrase=original.slice(entries[i].a,entries[j+right.length-1].z);
        if(/[0-9٠-٩]/.test(phrase))continue;
        const normalized=tokens(phrase).join(' ');
        if(!choices.has(normalized))choices.set(normalized,{t:phrase,at:page.at,b:page.b,p:page.p,ids:[]});
        choices.get(normalized).ids.push(page.at);
      }
    }
  }
  return {choices,pages};
}

async function checkReading(B,pages,row){
  const view=Object.create(B);
  view.read=async locations=>pages.filter(p=>locations.includes(p.at));
  const verdict=await verifyReading(view,row,[...new Set(row.ids)]);
  return {text:row.t,title:B.about(row.b).title,b:row.b,p:row.p,...verdict};
}

// Multiple plausible completions never establish the missing wording.
// Their independent citations may still be useful to the reader.
// The gap boundaries are known. Compare only the missing spans, keeping
// original spelling. These warnings never authorize a shared attribution.
export function compareGaps(key,versions){
  const halves=key.split(' * ');
  if(halves.length!==2||versions.length<2)return null;
  const [left,right]=halves.map(tokens);
  const spans=[];
  for(const {text} of versions){
    const pieces=[...text.matchAll(/[ء-ي\u064b-\u065f\u0670\u0640]+/g)].filter(m=>tokens(m[0]).length);
    const sequence=pieces.map(m=>tokens(m[0])[0]);
    const end=sequence.length-right.length;
    if(left.length<3||right.length<3||end<=left.length||end-left.length>3||
       !left.every((w,i)=>w===sequence[i])||!right.every((w,i)=>w===sequence[end+i]))return null;
    spans.push(text.slice(pieces[left.length].index,pieces[end-1].index+pieces[end-1][0].length));
  }
  const flags=[];
  const names=new Set(versions.map(v=>v.name).filter(Boolean));
  if(names.size>1)flags.push('اختلف القائل المنسوب إليه النص');
  if(versions.some(v=>!v.name))flags.push('لم تثبت نسبة بعض الصيغ');
  for(const [label,re] of [
    ['النفي والاستثناء',/^(لا|لم|لن|ليس(?:ت|تا|ا|وا|ن)?|لس(?:ت|تم|تما|تن|نا)|ب?غير|بلا|ب?دون|الا|ما)$/],
    ['الشرط والتقييد',/^(ان|اذا|حتي|لو|لولا|انما|لكن|بل|او|بشرط|متي|اما|كلما|عندما|بشريطه|حالما|حيثما|مهما)$/],
    ['الترتيب والزمن',/^((?:قبل|بعد)(?:ه|ها|هما|هم|هن|نا|كم|ك|ي)?|الاول[ي]?|الاخر|الاخير[ه]?|الثاني[ه]?|الثالث[ه]?|ثم|يوميذ|ابدا|لاحقا|سابقا)$/],
    ['العدد والشمول',/^(كل|كلا|كلتا|بعض|جميع|ساير|معظم|نصف|ربع|ثلث|الغالب|اغلب|كافه|مرتين|احد|واحده?|اثنتين|اثنين|اثنان|اثنتان|(?:ثلاث|اربع|خمس|ست|سبع|ثماني|تسع|عشر)[ها]?|اكثر|اقل)$/]
  ]){
    // Compare scope markers, not the conjunction prefixed to a marker.
    // Try the whole word first: the initial waw in واحد is part of it.
    const markers=spans.map(s=>tokens(s).map(w=>re.test(w)?w:w.replace(/^[وف]/,'')).filter(w=>re.test(w)).join(' '));
    if(new Set(markers).size>1)flags.push('راجع '+label);
  }
  return {spans,flags};
}


export async function parallelReadings(B,key,ids){
  const group=await gapEvidence(B,key,ids);
  if(!group)return [];
  const out=[];
  for(const row of [...group.choices.values()].slice(0,4)){
    out.push(await checkReading(B,group.pages,row));
  }
  return out;
}

export async function resolveGap(B,key,ids){
  const group=await gapEvidence(B,key,ids);
  if(!group||group.choices.size!==1)return null;
  return checkReading(B,group.pages,group.choices.values().next().value);
}
function search(root,kind,query,word){
  const script=fileURLToPath(new URL('./semantic_atm.py',import.meta.url));
  const cmd=process.env.WAQTI_PYTHON||'python3';
  const args=[script,root,'search',kind,query];
  if(word)args.push(word);
  const run=spawnSync(cmd,args,{encoding:'utf8',windowsHide:true});
  if(run.error)throw run.error;
  if(run.status!==0)throw Error(run.stderr);
  const rows=load(path.join(root,kind+'.json'));
  return JSON.parse(run.stdout).map(x=>rows[x.row]);
}

// Short standalone entries only. Never join glosses from different works,
// or silently treat illustrations, fragments or scripture as a definition.
export async function otherGlosses(X,word){
  await X.open();
  if(!/^[ء-ي]{2,}$/.test(bare(word)))return [];
  const spellings=new Set([bare(word),'ال'+bare(word)]);
  const ids=[...new Set([...spellings].flatMap(w=>X.under(skin(w))))];
  if(!ids.length||ids.length>160)return [];
  const out=[],seen=new Set();
  for(const [i,e] of await X.read(ids)){
    if(![7028,13939].includes(e.b)||!spellings.has(bare(e.h)))continue;
    for(const [k,text] of e.s.entries()){
      const s=bare(text).trim();
      if(s.length<5||s.length>165||/[﴿﴾«»"…]|\.\.|[{}]|[(:،؛-]$|القرآن|التنزيل|الله|حديث|يقال|قوله|قال |سورة|روى|باب ال|انظر|مثلا|ومنه$|[{}*]|في الحديث|تنزيل|تعالى|وفيه|في الأثر/.test(s))continue;
      if((s.match(/\(/g)||[]).length!==(s.match(/\)/g)||[]).length||seen.has(s))continue;
      seen.add(s);
      out.push({i,k,b:e.b,p:e.p,at:e.at,word:e.h,definition:text,book:DICT[e.b][0]});
    }
  }
  return out.slice(0,8);
}


// Development thresholds for raw class-1 scores, not probabilities.
export function contextualOrder(choices,scores,query,word){
  if(!Array.isArray(scores)||!scores.length||scores.length>choices.length||
    scores.some(s=>!Number.isFinite(s)))return choices;
  const eligible=scores.map((s,j)=>[7028,13939].includes(choices[j].b)?-Infinity:s);
  const strongest=Math.max(...eligible);
  if(strongest<0){
    for(let j=0;j<scores.length;j++){
      if([7028,13939].includes(choices[j].b)&&scores[j]>=1.5)eligible[j]=scores[j];
    }
  }
  const best=eligible.indexOf(Math.max(...eligible));
  const margin=eligible[best]-Math.max(...eligible.filter((_,i)=>i!==best));
  const threshold=scores[0]<1&&margin>.7&&scores[best]>-.5 ? .9 : 1.8;
  if(best===0||scores[best]<-.8||scores[best]-scores[0]<threshold)return choices;
  const c=choices[best];
  const [start,...rest]=bare(c.definition).split(':');
  if(rest.length&&!/ ي[^ ]+[، ]/.test(bare(c.word))&&!/^(?:اسم |مصدر )/.test(start)){
    const terms=cues(parts(start),skin(word));
    const context=cues(parts(query),skin(word));
    if(terms.size&&![...terms].some(t=>context.has(t)))return choices;
  }
  return [c,...choices.filter((_,i)=>i!==best)];
}

async function judgeContext(root,choices,query,word,X,scoreBatch){
  if(choices.length<2||process.env.WAQTI_GLOSS!=='1')return choices;
  const script=fileURLToPath(new URL('./gloss_rank.py',import.meta.url));
  const pool=[...choices.slice(0,12),...await otherGlosses(X,word)];
  const input={q:query,w:word,choices:pool.map(c=>({definition:c.definition}))};
  if(scoreBatch){
    try{
      const scores=await scoreBatch(script,path.join(root,'gloss76'),input);
      const best=contextualOrder(pool,scores,query,word)[0];
      return [best,...choices.filter(c=>c!==best)];
    }catch{
      console.error('تعذر تشغيل نموذج السياق المحلي. استُخدم ترتيب المعجم وحده.');
      return choices;
    }
  }
  const result=spawnSync(process.env.WAQTI_PYTHON||'python3',[script,path.join(root,'gloss76')],{
    input:JSON.stringify(input),encoding:'utf8',timeout:60000,windowsHide:true
  });
  if(result.status!==0){
    console.error('تعذر تشغيل نموذج السياق المحلي. استُخدم ترتيب المعجم وحده.');
    return choices;
  }
  const best=contextualOrder(pool,JSON.parse(result.stdout),query,word)[0];
  return [best,...choices.filter(c=>c!==best)];
}


export async function main(args=process.argv.slice(2),scoreBatch){
  const [root,lib,mode,query,word]=args;
  if(!lib||!['export','word','quote','library'].includes(mode))throw Error('Expected INDEX LIBRARY export|word|quote');
  const env=local(lib);
  if(mode==='export'){
    const real=fs.realpathSync(root);
    const repo=fs.realpathSync(fileURLToPath(new URL('../../',import.meta.url)));
    const rel=path.relative(repo,real);
    if(!rel||(!rel.startsWith('..'+path.sep)&&!path.isAbsolute(rel)&&rel!=='..'))throw Error('Use an external index folder');
    fs.writeFileSync(path.join(root,'senses.json'),JSON.stringify(await exportSenses(desk(env).X)),{flag:'wx'});
    return;
  }
  if(!query||mode==='word'&&!word)throw Error('Missing context or lemma');
  if(mode==='library'){
    const {librarySearch}=await import('./library-search.mjs');
    return librarySearch(root,library(env).b,query);
  }
  if(mode==='quote'){
    const key=gapKey(query);
    if(key){
      const B=library(env).b;await B.open();
      const index=load(path.join(root,'gaps.json'));
      if(B.edition!==index.edition)throw Error('Library version mismatch');
      let ids=index.refs[key];
      for(const filename of ['gaps72.json','gaps76.json']){
        const extraPath=path.join(root,filename);
        if(!fs.existsSync(extraPath))continue;
        const extra=load(extraPath);
        if(extra.edition!==B.edition)throw Error('Library version mismatch');
        if(extra.refs[key])ids=[...new Set([...(ids||[]),...extra.refs[key]])];
      }
      const scanned=!!ids;
      if(!ids)ids=await lookupGap(B,key,query,path.join(root,'quote-triples.bin'));
      if(!ids.length){
        const [a,b]=key.split(' * ');
        const broad=fs.existsSync(path.join(root,'extended-locations.json'));
        const catalog=load(path.join(root,broad?'extended.json':'sayings.json'));
        const links=load(path.join(root,broad?'extended-locations.json':'locations.json'));
        if(B.edition!==links.edition)throw Error('Wrong edition');
        const possible=catalog.filter(r=>{
          const literal=tokens(r.t).join(' ');
          return literal.startsWith(a+' ')&&literal.endsWith(' '+b);
        });
        ids=[...new Set(possible.flatMap(r=>links.refs[r.at+'|'+norm(r.t)]||[]))];
      }

      const versions=ids?await parallelReadings(B,key,ids):[];
      if(versions.length>1)return {comparison:compareGaps(key,versions),status:'وردت صيغ مختلفة. لا يمكن الجزم بالكلمات المحذوفة. كل نسبة تخص النص الذي معها فقط.',candidates:versions};
      const result=versions[0];
      if(result)return {status:scanned?'النص الكامل من الكتاب. النسبة تخص الصياغة الكاملة وحدها.':'صيغة مرشحة من بحث جزئي. قد توجد صيغ أخرى، والنسبة تخص النص المعروض وحده.',candidates:[result]};
    }
  }
  const extended=fs.existsSync(path.join(root,'atm','extended.progress'));
  const collection=extended?'extended':'sayings';
  const rows=search(root,mode==='word'?'senses':collection,query,word);
  if(mode==='word'){
    const X=desk(env).X;
    const direct=await expression(X,word,query);
    let candidates=rankEntries(await reopenSenses(X,rows,word),word,query);
    if(direct){
      candidates=[direct,...candidates.filter(c=>c.definition!==direct.definition)];
      return {status:'وجدت تعبيرًا مطابقًا في المعجم. هذه معانيه المرشحة بحسب السياق.',candidates:candidates.slice(0,3)};
    }
    candidates=await judgeContext(root,candidates,query,word,X,scoreBatch);
    return {status:'معان مرشحة من المعجم',candidates:candidates.slice(0,3)};
  }
  const B=library(env).b;await B.open();
  const all=load(path.join(root,extended?'extended-locations.json':'locations.json'));
  if(B.edition!==all.edition)throw Error('Library version mismatch');
  const uncertain=/…|\.{3}/.test(query);
  const literal=rows.filter(r=>tokens(r.t).join(' ')===tokens(query).join(' '));
  const hits=uncertain?[]:literal.length?literal:rows.filter(r=>matchesFragment(query,r.t));
  // Only show a related reading as such. Do not carry its name across to the user text.
  const variants=new Set(readings(query).map(t=>tokens(t).join(' ')));
  const similar=rows.filter(r=>variants.has(tokens(r.t).join(' ')));
  const alternative=!uncertain&&!hits.length&&similar.length===1;
  const out=[];
  for(const row of (hits.length===1?hits:alternative?similar:rows.slice(0,3))){
    const source=(await B.read([row.at]))[0];
    if(!source||source.b!==row.b||source.p!==row.p||
       !(' '+norm(source.text)+' ').includes(' '+norm(row.t)+' '))continue;
    const result=(hits.length===1||alternative) ? await verifyReading(B,row,all.refs[row.at+'|'+norm(row.t)]||[]) : {name:'',evidence:[]};
    out.push({text:row.t,b:row.b,p:row.p,title:B.about(row.b).title,...result});
  }
  if(alternative)return {status:'وجدت صياغة قريبة. النسبة تخص نص الكتاب وحده.',candidates:out};
  return {status:'النسبة تخص النص المعروض فقط. التشابه وحده لا يثبت القائل.',candidates:out};
}

if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url){
  const result=await main();if(result)console.log(JSON.stringify(result,null,2));
}
