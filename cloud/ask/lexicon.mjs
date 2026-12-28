// The meaning of a word from the dictionaries, in their own words. A word is found by its written forms (the verb, its present, its source,
// its plural) and else by its root; the sense that fits the page is chosen by the words around it, or by the small decision model for a
// fraction of a neuron. Nothing here is written by a model.
import { key, plain, words } from './shelf.mjs';

export const DICT = { 29511: ['معجم اللغة العربية المعاصرة', 'أحمد مختار عمر'], 7028: ['المعجم الوسيط', 'مجمع اللغة العربية'], 23193: ['مختار الصحاح', 'الرازي'], 12145: ['المصباح المنير', 'الفيومي'], 23636: ['المفردات في غريب القرآن', 'الراغب الأصفهاني'], 23691: ['النهاية في غريب الحديث والأثر', 'ابن الأثير'], 1406: ['المغرب في ترتيب المعرب', 'المطرزي'], 7312: ['التعريفات', 'الجرجاني'], 13939: ['التعريفات الفقهية', 'البركتي'], 1214: ['معجم لغة الفقهاء', 'محمد رواس قلعجي'], 30053: ['الكاشف لدقائق المفردات القرآنية', 'إيمان بنت عبد اللطيف كردي'], 21710: ['مقاييس اللغة', 'ابن فارس'], 7283: ['القاموس المحيط', 'الفيروزآبادي'] };
const MARK = /[\u0610-\u061a\u0640\u064b-\u065f\u0670\u06d6-\u06ed]/g; export const bare = s => s.replace(MARK, ''), skin = w => plain(bare(w)).replace(/[^ء-ي]/g, '');
const PRE = ['وال', 'فال', 'بال', 'كال', 'ولل', 'فلل', 'لل', 'ال', 'وب', 'فب', 'ول', 'فل', 'وس', 'فس', 'وك', 'و', 'ف', 'ب', 'ل', 'ك', 'س'], SUF = ['كموها', 'تموها', 'هما', 'كما', 'تما', 'تها', 'تهم', 'ناها', 'ناهم', 'ها', 'هم', 'هن', 'كم', 'كن', 'نا', 'ني', 'وا', 'تم', 'تن', 'ات', 'ون', 'ين', 'ان', 'ته', 'تي', 'تك', 'يه', 'ه', 'ي', 'ك', 'ت', 'ا', 'ن'];
/** the shapes under which a written word may stand in a dictionary, each with what it costs to believe it */
export function shapes(word) {
  const w = skin(word), out = new Map(), add = (x, c) => { if (x.length > 1 && !(out.get(x) <= c)) out.set(x, c); }; add(w, 0); const heads = [[w, 0]]; for (const p of PRE) if (w.startsWith(p) && w.length - p.length > 1) heads.push([w.slice(p.length), p.endsWith('ال') || p.endsWith('لل') ? .04 : .3]);
  for (const [h, c] of heads) { add(h, c); for (const s of SUF) if (h.endsWith(s) && h.length - s.length > 1) { const b = h.slice(0, -s.length), k = c + (s === 'ا' ? .12 : s === 'ه' || s === 'ت' ? .3 : .32) + (b.length < 3 ? .5 : 0); add(b, k); if (/^(ت|ات|تها|ته|تي|تك|تهم)$/.test(s)) add(b + 'ه', k - .04); if (/^(ت|نا|تم|تما|تن|ني|ن|وا)$/.test(s)) for (const v of ['ي', 'ا']) add(b + v, k + .12); if (/^(ت|نا|تم|وا|ن)$/.test(s) && b.length === 2) add(b + b[1], k + .1); } if (h.endsWith('اء') || h.endsWith('ا')) add(h.replace(/اء?$/, 'ي'), c + .2); }
  return [...out].sort((a, b) => a[1] - b[1]);
}
// ---------------------------------------------------------------- the root of a word, by trial
const WEAKL = 'اوي', FRONT = ['است', 'مست', 'يست', 'تست', 'ان', 'من', 'ين', 'مت', 'يت', 'تت', 'ت', 'م', 'ا', 'ي', 'ن'];
export function roots(word, has) {
  const S = new Map(), add = (r, s) => { if (r.length > 1 && has(r) && !(S.get(r) >= s)) S.set(r, s); }, forms = shapes(word).filter(x => x[1] < .9).slice(0, 14);
  for (const [f, cost] of forms) { const base = 1 - cost * .7; add(f, base + .1); const stems = [[f, 0]]; for (const p of FRONT) if (f.startsWith(p) && f.length - p.length > 1) stems.push([f.slice(p.length), .1]); for (const [t, c] of stems) { if (t.length > 7) continue; const b = base - c, pick = (k, cur, bad) => { if (cur.length > 4) return; if (k === t.length) { const v = b - bad * .22; if (cur.length === 3) { add(cur, v); if (cur[1] === 'ا') for (const x of 'وي') add(cur[0] + x + cur[2], v - .04); if (WEAKL.includes(cur[2])) for (const x of WEAKL) add(cur.slice(0, 2) + x, v - .05); if (WEAKL.includes(cur[0])) for (const x of WEAKL) add(x + cur.slice(1), v - .07); } else if (cur.length === 4) add(cur, v - .02); else if (cur.length === 2) { add(cur + cur[1], v - .03); add(cur, v - .06); for (const x of 'وي') { add(cur + x, v - .12); add(cur[0] + x + cur[1], v - .1); add(x + cur, v - .14); } } return; } pick(k + 1, cur + t[k], bad); if (WEAKL.includes(t[k])) pick(k + 1, cur, bad); else if ('تنمسه'.includes(t[k])) pick(k + 1, cur, bad + 1); }; pick(0, '', 0); } }
  return [...S].sort((a, b) => b[1] - a[1]).slice(0, 10);
}
/** the clause of a classical entry in which the word itself is explained */
export function clause(x, word) {
  const t = x.replace(/\s+/g, ' '), S = new Map(shapes(word).filter(s => s[1] < .5)); let best = null; for (const m of t.matchAll(/[\p{L}\p{M}\u0640]+/gu)) { const f = skin(m[0]), g = f.replace(/^(وال|فال|بال|كال|لل|ال)(?=.{2})/, ''), c = S.get(f) ?? S.get(g); if (c === undefined) continue; let s = 3 - c * 2.4; const after = t.slice(m.index + m[0].length, m.index + m[0].length + 4), prev = t.slice(Math.max(0, m.index - 2), m.index); if (/^\s*[)\]»]?\s*:/.test(after)) s += 1.4; if (/[(«]\s*$/.test(prev)) s += .5; s -= Math.min(1.2, m.index / 2500); if (!best || s > best.s) best = { s, a: m.index, z: m.index + m[0].length }; }
  if (!best) return null; let a = best.a; const back = t.slice(Math.max(0, a - 90), a), c = Math.max(back.lastIndexOf('. '), back.lastIndexOf('؛'), back.lastIndexOf('، و'), back.lastIndexOf(': ')); a = c >= 0 ? a - back.length + c + 1 : a < 90 ? 0 : a - back.length + back.indexOf(' '); let z = best.z; const on = t.slice(z, z + 260), stop = [...on.matchAll(/[.؛]\s/g)].map(q => q.index).find(q => q > 45); z += stop !== undefined ? stop + 1 : on.lastIndexOf(' ') > 150 ? on.lastIndexOf(' ') : on.length; return { s: best.s, text: t.slice(a, z).replace(/^[\s،؛:.)\]»]+/, '').trim() };
}

/** all the dictionaries in one: the forms and the roots in memory (1.4 MB), the entries read from the bucket in small blocks */
export class Lexicon {
  constructor(store, at = 'w/') { this.store = store; this.at = at; }
  open() { return this.opening ||= this.load().catch(e => { this.opening = null; throw e; }); }
  async load() { const [k, b, m] = await Promise.all(['keys.bin', 'blocks.bin', 'meta.json'].map(f => this.store.get(this.at + f))), a = new Uint32Array(k), n = a.length / 2, l = new Uint32Array(b); this.keys = a.subarray(0, n); this.ids = a.subarray(n); this.start = new Float64Array(l.length + 1); for (let i = 0; i < l.length; i++) this.start[i + 1] = this.start[i] + l[i]; const h = JSON.parse(new TextDecoder().decode(m)); this.n = h.n; this.block = h.block; this.letters = Uint16Array.from(h.letters, c => c.charCodeAt(0)); this.kept = new Map(); return this; }
  /** the entries that stand under a form, or under a root written «r:…» */
  under(w) { const k = key(w), K = this.keys, out = []; let a = 0, z = K.length; while (a < z) { const m = (a + z) >> 1; if (K[m] < k) a = m + 1; else z = m; } for (; a < K.length && K[a] === k; a++) out.push(this.ids[a]); return out; }
  async read(ids) {
    const want = [...new Set(ids.map(i => Math.floor(i / this.block)))]; await Promise.all(want.filter(b => !this.kept.has(b)).map(async b => { const p = this.store.range(this.at + 'text.bin', this.start[b], this.start[b + 1] - this.start[b]).then(async z => { const x = new Uint8Array(await new Response(new Blob([z]).stream().pipeThrough(new DecompressionStream('deflate-raw'))).arrayBuffer()), o = new Uint16Array(x.length); let n = 0; for (let i = 0; i < x.length; i++) { const c = x[i]; if (c < 128) o[n++] = c; else if (c < 255) o[n++] = this.letters[c - 128]; else { const l = x[++i]; for (const ch of new TextDecoder().decode(x.subarray(i + 1, i + 1 + l)).split('')) o[n++] = ch.charCodeAt(0); i += l; } } return new TextDecoder('utf-16le').decode(o.subarray(0, n)).split('\n'); }); this.kept.set(b, p); p.catch(() => this.kept.delete(b)); }));
    const out = new Map(); for (const i of ids) { const b = Math.floor(i / this.block), L = await this.kept.get(b), c = (L[i - b * this.block] || '').split('\t'); if (c.length > 5) out.set(i, { i, b: +c[0], p: +c[1], at: c[2], r: c[3], h: c[4], s: c.slice(5) }); } while (this.kept.size > 160) this.kept.delete(this.kept.keys().next().value); return out;
  }
}
// Context features rank attested senses only. Never add text to the definition.
const groups=[
 ['ماء','مياه','ينبوع','نبع','ينابيع','نهر','شرب','شربت','تدفق','سقى','يسقي','سقا','تفجرت','ينابيع'],
 ['منزل','مبيت','يسكن','سكن','مسكن','يسكنه','دار','سكني'],
 ['لغة','لغات','يتحدث','لسان','لهجة','ينطق','عربي','يتكلم'],
 ['فم','ذوق','تذوق','ذاق','طعم','طعام','مذاق'],
 ['مقام','رفعة','منزلة','شرف','قيمة','اجتماعية','جدارة'],
 ['حب','هوي','عشق','شوق','شوقه','أحبه','عشقه','لمحبوبه','محبة','مشتاق','محبوب','حبيب'],
 ['زمن','سنين','سنة','سنوات','عام','أعوام','قرن','قرون','مدة','عشرة'],
 ['سفر','طريق','مسافر','رحلة','راحل','سار','قافلة','ارتحال','رحيل'], ['يمشي','قدم','قدمين','ساق','فخذ','مشية'],
 ['كتابة','كتب','قلم','كتاب','ورق','حروف','سطور','سطر','حبر','خط','رسم'],
 ['أذن','سمع','صوت','صدى','أصوات','ضجيج','ضوضاء','موسيقى','يسمع'],
 ['غذاء','طعام','أكل','أطعمة','طبخ','يأكل','تناول','خبز','جوع','وجبة','مطبخ'],
 ['حرب','جيش','جنود','قتال','سلاح','معركة','جندي','محارب','حارب','قتال','قاتل','عدو'],
 ['تجارة','شراء','اشترى','بائع','مشتري','صفقة','ثمن','سعر','سوق','بضاعة','تاجر'],
 ['سماء','نجوم','كوكب','قمر','شمس','فلك','فضاء','جرم','نجم','كواكب'],
 ['قصيدة','أبيات','شاعر','وزن','قافية','عروض','شطر','نظم','شعري'],
 ['مرض','مريض','دواء','طب','طبيب','شفاء','علاج','صحة','عالج','مستشفى'],
 ['بحر','موج','شواطئ','شاطئ','سفينة','سفن','ميناء','أبحر','بحار','أمواج'],
 ['درس','دراسة','تلميذ','طالب','معلم','تعلم','مدرسة','جامعة','طلاب','تعليم','مدرس'],
 ['غضب','تأنى','غضبه','ثورة','انفعال','حليم','غاضب','غضبان','يستفز'],
 ['جاسوس','تجسس','يتجسس','جواسيس','مخابرات','استطلاع','أخبار','عدو','خصم','أوفد','راقب','يراقب','تحركات','سرا','رصد','تجسس','تسلل'],
 ['بصر','ابصار','نظر','رؤية','رؤيه','رأى','عدسة','قرنية'],
 ['شجر','شجرة','اشجار','جذع','اغصان','غصن','نبات'],
 ['راية','علم','رفرف','لواء','مرفوع','يرفرف'],
 ['اتفاق','أبرم','أبرمت','طرفين','تعاقد','عقد','توقيع','وقع','بيع','ايجار'],
 ['ليل','فجر','شروق','صباح','صباحا'],
 ['شامة','وجه','خد','بشرة','وجنة','داكنة','جلد'],
 ['ام','اخ','قرابة','اقارب','والدة','عائلة','أخت','أخته','أخيه','أبناء']
].map(g=>new Set(g.map(skin)));
const baseForm=w=>skin(w).replace(/^(?:[وفبك]?ال|لل)(?=.{2})/,'');
const termsOf=s=>(s.match(/[ء-ي\u064b-\u0652]+/g)||[]).map(baseForm);
// Contextual collocations can use different vocabulary from the definition.
// Require both a cue in the reader's sentence and a related term in the definition.
// These sets affect ranking only; the displayed text must still come from the lexicon.
const extendedFields = [
 ['طبيب جراح مستشفى مريض آلام ألم عيادة إصابة أصيب جسم نبض عظام جرح', 'عضو جسم بدن تش طب إنسان عظم عضلي مرض طبي جراحة'],
 ['غصن تربة شجرة أشجار نبتة نبات فروع بذور جذور', 'نبت نبات نباتية نت شجر شجرة ورق نباتي'],
 ['انتخاب انتخابات مرشح فاز فرز اقتراع ناخب', 'اقتراع تصويت انتخاب رأي منتخب'],
 ['عروض قافية شعر قصيدة شطر أبيات قصائد شاعر', 'شعر شطر موزون وزن عروض شعري قصيدة'],
 ['حساب رياضيات عدد أعداد رياضي جمع طرح ضرب قسمة تربيعي', 'جب حس عدد حساب رياضي أعداد رياضيات'],
 ['طباعة طبع طابعة مطبعة كتاب كتابة قلم صحيفة رسالة حبر مطبوع', 'طبع يكتب كتابة طباعة ورق صحيفة مكتوب'],
];
const fields = [
 ['أسلاك سلك كهرباء مصباح موصل كهربائي جهد بطارية تيار', 'كهرباء كهربائي شحنة إلكترونات تيار'],
 ['إذاعة راديو بث بثت تلفزيون مذيع مذياع تردد', 'أثير إذاعي إذاعة تردد موجية موجات تلفزيون تلفزيوني بث'],
 ['محصول مزارع زراعة فلاح زرع حصد قمح مزرعة سقي حراثة', 'زراعة زراعية زرع مزروع محصول فلاحة'],
 ['تلاميذ تلميذ مدرسة مدرس معلم دراسة يدرس مدارس طالب طلاب مادة دراسي', 'تلاميذ صف مدرسة تعليم مدارس دراسة دراسي مقرر'],
 ['قانون نصوص لائحة قضائية مخالفة قواعد تشريع دستور تشريعي معاهدة', 'قانون دستور معاهدة شرعي تشريع لائحة قانونية'],
 ['وظيفة عمل عامل موظف موظفين عزل مدير عمال شركة', 'وظيفة عمل عزل عامل إدارة إداري مكتب مهنة أجر'],
 ['مسرحية ممثل مسرح تمثيل مخرج عرض مسرحي سينما شخصية', 'تمثيل ممثل مسرح مسرحية سينما مسرحي فن شخصية'],
 ['مشهور شهرة فنان نجومية لمع معروف سينما', 'شهرة مشهور لمعان نبوغ ذائع'],
 ['كرة ركل ركلها ملعب لاعب رياضة قدم رياضي', 'أداة لعبة لعب رياضة مستديرة رياضي قدم'],
 ['نبضات نبض خفقان دقات شرايين أوردة دم عضلة', 'قلب عضلي دم عضلة أوردة شرايين'],
 ['دوّن دون خط كتب قلم كتابة بيضاء بياض صفحة حبر', 'كتابة يكتب قرطاس ورق تدوين'],
 ['زهور أزهار أزهر تفتحت زهر براعم نوار', 'زهر زهور أزهار نوار'],
 ['ظلام أضاء إضاءة شعاع مصباح ضوء شمس منير', 'ضوء إضاءة ضياء سطوع إشراق'],
 ['غنم ماعز قافلة بعير إبل ناقة جمل قطيع', 'إبل ماشية بعير ناقة حيوان'],
 ['قصيدة شاعر نظم قصائد قافية موزونة مقفاة أبيات', 'موزون مقفى قصيدة قافية شعر عروض شعري وزن'],
 ['مشط خصلات سرح تمشيط فروة رأس حلاقة', 'شعر فروة جلد رأس زوائد خيطية'],
 ['زجر عنف نهر توبيخ وبخ صرخ صياح', 'زجر وبخ توبيخ ردع انتهر'],
 ['أثر تأثير سبب أسباب مسبب عوامل ظاهرة حدوث نتيجة', 'سبب مسبب باعث مؤثر تأثير عامل'],
 ['سكين سيف شحذ نصل شفرة قطع قاطع حاد', 'طرف حاد شفرة قاطع سيف سكين']
];
const fieldSets=groups=>groups.map(([a,b])=>[new Set(a.split(' ').map(skin)),new Set(b.split(' ').map(skin))]);
const regular=fieldSets(fields),extended=fieldSets([...extendedFields,...fields]);

export function fieldsFor(word,around,contextual=false){
  if(!around) return [];
  const omit=baseForm(word);
  const cues=new Set(termsOf(around).filter(w=>w.length>=3 && w!==omit));
  return (contextual?extended:regular).filter(([terms])=>[...cues].some(w=>terms.has(w) ||
    (w.length>=4 && terms.has(w.replace(/(?:ها|هم|ه|ي)$/,'')))));
}
function fieldBonus(active,word){
  if (!active.length) return ()=>0;
  const own=baseForm(word);
  return t=>{
    const words=termsOf(t.split(/["﴿؛.]/)[0].slice(0,115)).filter(w=>w!==own);
    let best=0;
    for(const [,terms] of active){
      const hits=new Set(words.filter(w=>terms.has(w)));
      if(hits.size)best=Math.max(best,hits.size===1?1.55:2.05);
    }
    return best;
  };
}
function contextBonus(word,around){
 const own=baseForm(word),ignore=new Set([own,'هذه','هذا','كان','التي','الذي','علي','من','الي','في','عن','قال','وقد','كلمه','معني','رجل','شخص']);
 const context=new Set(termsOf(around).filter(w=>w.length>1&&!ignore.has(w)));
 const phrase=termsOf(around).join(' ');
 const active=groups.filter(g=>[...context].some(w=>g.has(w)||w.length>=4&&g.has(w.slice(0,-1))));
 return t=>{
   if(!context.size)return 0;
   // Only reward a whole example or a multiword collocation, never the head alone.
   const examples=t.split('"').filter((_,i)=>i%2).flatMap(x=>x.split(/- |[؛]/));
   let match=0;
   for(const x of examples){
     const ws=termsOf(x);
     if(ws.length<2 || !ws.some(w=>!ignore.has(w)&&w.length>2))continue;
     const part=ws.join(' ');
     if(part===phrase && ws.length>=3) return 4.1;
     if((' '+phrase+' ').includes(' '+part+' '))match=Math.max(match,1.3);
   }
   const terms=new Set(termsOf(t.split(/[﴿.؛]/)[0].slice(0,135)).filter(w=>!ignore.has(w)));
   const direct=[...terms].filter(w=>w.length>=3&&context.has(w)).length;
   const related=active.some(g=>[...terms].some(w=>g.has(w)||w.length>=4&&g.has(w.slice(0,-1))));
   return match+Math.min(2.5,direct*.8+(related?1.45:0));
 };
}
const VOWEL = /[\u064b-\u0650\u0652]/;
/** do the vowels written on the page agree with those of the dictionary's head? */
export function vowels(word, head) {
  const cut = t => { const o = []; for (const c of t.replace(/[\u0640\u0670]/g, '')) { if (/[ء-ي]/.test(c)) o.push([plain(c), '']); else if (o.length && /[\u064b-\u0652]/.test(c)) o.at(-1)[1] += c; } return o; }, W = cut(word); if (!W.some(x => VOWEL.test(x[1]) || x[1].includes('\u0651'))) return 0; let best = -1;
  for (const h of head.split(/[\s/،()]+/)) { const H = cut(h); if (H.length < 2) continue; for (let o = 0; o <= W.length - Math.min(H.length, W.length) && o < 4; o++) { let s = 0, n = 0, ok = true; for (let i = 0; i < Math.min(H.length, W.length - o); i++) { if (H[i][0] !== W[o + i][0]) { if (i < 2) ok = false; break; } if (i === H.length - 1) break; const article=i===0&&o>=2&&W[o-1][0]==='ل'&&/[تثدذرزسشصضطظلن]/.test(H[0][0]);const written=W[o+i][1], a=(article?written.replace(/ّ/g,''):written).replace(/[\u064b-\u064d]/g, ''), b = (article?H[i][1].replace(/ّ/g,''):H[i][1]).replace(/[\u064b-\u064d]/g, ''); if (!a || !b) continue; n++; s += a === b ? 1 : -1.5; } if(ok&&!n)best=Math.max(best,0); if (ok && n) best = Math.max(best, s / n); } } return best;
}
/** a hamza heard inside the word is part of its root: «أطؤها» is of «وطئ» and never of «طوى» */
const HAMZA = w => /[ؤئء]|[ء-ي][\u064b-\u0652]*أ/.test(w.replace(/^(و|ف|س|ل|ب|ك)?[\u064b-\u0652]*أ/, 'ا').replace(/اء?$/, 'ا'));
const DERIVED = /^\(?(انظر\s*:|صفة مشبهة تدل|اسم فاعل من|اسم مفعول من|صيغة مبالغة من|صفة مشبهة تدل على|مؤنث|جمع|مثنى|انظر|اسم المر[ةّ]|لغة في)\s+\S+(\s+(و|أو|من)?\S+)?\.?\s*$/, lean = w => skin(w).replace(/^(وال|فال|بال|كال|لل|ال|و|ف|ب|ل|ك)(?=.{3})/, '').replace(/(هما|ها|هم|هن|ات|ون|ين|ان|نا|ه|ي|ا)$/, m => m.length > 2 ? m : '');
/** the senses a word may have, the likeliest first: { b, p, h, text, score }. around: the words beside it; kind: quran, hadith, law or nothing */
function markedHead(t,word) {
  const first = (t.match(/[ء-ي\u064b-\u0652]+/g)||[]).slice(0,4).find(w=>baseForm(w)===baseForm(word));
  if (!first) return 0;
  const v = vowels(word,first.replace(/^ا[َُِ]?ل[َُِْ]?/,''));
  return v > 0 ? .55 : v < 0 ? -1.8 : 0;
}
// Equal lookup scores occasionally come from homographs with the same
// spelling. Prefer the meaning corroborated independently by a second lexicon.
function preferCorroborated(out) {
  if (out.length < 2) return;
  const high = Math.max(...out.map(s=>s.score));
  const tied = out.filter(s => s.score===high);
  if (tied.length<2) return;
  const features = t => termsOf(t.split(/["﴿]/)[0].slice(0,100)).filter(w=>w.length>=4 && !COMMON.has(w));
  for (const s of tied) {
    const ws = new Set(features(s.text));
    if (out.some(o=>o.b!==s.b && o.score>=high-.6 && features(o.text).some(w=>ws.has(w)))) s.score+=.01;
  }
}
// Consult only definitions of neighbouring words. No examples, generated
// definitions or reader data are stored. A failed lookup keeps the base ranking.
const coreText=t=>t.split(/["«﴿]/,1)[0].slice(0,160);
const generic=new Set('فلان شخص امر شيء نحو غير نفسه صاحب يكون عمل واحد بين غيره عليه عند منه فيها الذي يقال اسم جمع مصدر رجل مثل كل لها قال على هذا لذلك كان هذه'.split(' ').map(skin));
function significant(t,omit) {
  return [...new Set(termsOf(t).filter(w=>w.length>=3 && w!==omit && !COMMON.has(w) && !generic.has(w)))];
}
async function neighbours(X,word,around,contextual){
  const own=baseForm(word);
  const tokens=termsOf(around);
  const index=tokens.indexOf(own);
  const closest=significant(around,own).sort((a,b)=>Math.abs(tokens.indexOf(a)-index)-Math.abs(tokens.indexOf(b)-index));
  const ids=new Map();
  for(const cue of closest.slice(0,3)){
    if(cue.length>own.length && cue.startsWith(own))continue;
    for(const [form,cost] of shapes(cue).slice(0,5)){
      if(cost>.45 || form===own || form.length<3)continue;
      const found=X.under(form).slice(0,2);
      for(const id of found)ids.set(id,form);
      if(found.length)break;
    }
  }
  const vocabulary=new Set();
  if(ids.size){
    for(const [id,e] of await X.read([...ids.keys()])){
      if(![29511,7028].includes(e.b)||baseForm(e.h.split(/[ /]/)[0])!==ids.get(id))continue;
      for(const t of e.s.slice(0,4)){
        if(/^(مصدر|اسم فاعل|اسم مفعول|صفة مشبهة)/.test(bare(t)))continue;
        for(const w of significant(coreText(t).slice(0,70),own))if(w.length>=4)vocabulary.add(w);
      }
    }
  }
  // The question may give a bare lemma even when the sentence has a determiner.
  const surface=(around.match(/[ء-ي\u064b-\u0652]+/g)||[]).map(skin);
  const nominal=surface.some(w=>baseForm(w)===own && w!==own && /^(?:[وفبك]?ال|لل)/.test(w))
    || index>0 && /^(في|من|علي|الي|عن|هذا|هذه|تلك|ذلك|بعد|قبل|عند|تحت|فوق)$/.test(tokens[index-1]);
  return {vocabulary,own,tokens,index,contextual,nominal:contextual&&nominal,article:/^(?:ال|وال|فال|بال|لل)/.test(skin(word))};
}
function lexicalFit(ctx,entry,noun,same,text){
  if(!ctx)return 0;
  const {own,tokens,vocabulary,index}=ctx;
  const def=coreText(text);
  if(ctx.contextual && /(?:دار (?:النشر|الكتب|المعارف)|بيروت|القاهرة)/.test(bare(def)) && /[٠-٩0-9]{3,4}/.test(def))return -6;
  const words=significant(def,own);
  const hits=words.filter(w=>vocabulary.has(w)&&!tokens.includes(w));
  const connected=Math.min(.95,hits.length*.48);
  // A whole phrase observed next to the lemma outweighs a distant topic.
  const adjacent=index<0 ? [] : tokens.slice(Math.max(0,index-2),index+3);
  const direct=words.filter(w=>w.length>=3 && adjacent.includes(w));
  const support=ctx.contextual && direct.length && entry.s.length>1 ? Math.min(.72,.36*direct.length) : 0;
  if(!same)return connected*.2;
  if(ctx.article && !noun)return -.45;
  if(ctx.nominal && !noun && index>=0)return -.52;
  const phrase=def.split(':');
  let collocation=0;
  if(phrase.length>1){
    const left=termsOf(phrase[0]);
    const modifiers=significant(phrase[0],own);
    if(left.includes(own)&&modifiers.length && (!ctx.article || noun)){
      if(modifiers.some(w=>tokens.includes(w)))collocation=1.2;
      else if(ctx.contextual && noun && index>=0 && modifiers.every(w=>!vocabulary.has(w))
        && left.length<=4 && !/^(?:كل|أحد) /.test(phrase[0]))collocation=-.48;
      else if(noun && !ctx.article && !hits.length && !/^(?:كل|أحد) /.test(phrase[0]))collocation=-.55;
    }
    if(!noun && index>=0 && ['في','علي','عن','من','الي'].includes(tokens[index+1])&&left.includes(tokens[index+1]))collocation+=.72;
  }
  // Prefer a definition under the actual headword over a derivative found
  // by root. An unvocalized word at the beginning of a sentence may be a verb.
  const asVerb=!ctx.article && !noun && (index===0 || tokens.some(t=>t===own+'ت'||t===own+'وا'||t==='ي'+own));
  return (ctx.article ? .25 : 1)*(connected+collocation+support) + (asVerb ? .46 : 0) + (ctx.nominal && noun ? .14 : 0)
    + (entry.b===29511 && tokens.length>=2 && !ctx.article ? .24 : 0);
}
export async function senses(X, word, { around = '', kind = '', max = 6, expand = false, contextual = false } = {}) {
  const scoreContext=contextBonus(word,around),field=fieldBonus(fieldsFor(word,around,contextual),word);
  const bonus=t=>{const score=scoreContext(t);return score>=4?score:score+field(t)};
  const deep = HAMZA(word); await X.open(); const got = new Map(); for (const [f, c] of shapes(word)) { if (c > 1) break; for (const i of X.under(f)) if (!(got.get(i)?.c <= c)) got.set(i, { c }); if (got.size > 90) break; }
  const R = roots(word, r => X.under('r:' + r).length > 0).slice(0, 5), byRoot = new Map(); for (const [r, s] of R) for (const i of X.under('r:' + r)) if (!byRoot.has(i)) byRoot.set(i, s); const near = [...got].sort((a, b) => a[1].c - b[1].c).slice(0, 44), E = await X.read([...near.map(x => x[0]), ...[...byRoot.keys()].slice(0, 60)]), near_ = new Set((around.match(/[ء-ي\u064b-\u0652]+/g) || []).map(lean).filter(w => w.length > 2)), out = [];
  const ctx=expand && around && near.length ? await neighbours(X,word,around,contextual).catch(()=>null) : null;
  const touch = t => { let n = 0; for (const w of new Set((t.match(/[ء-ي\u064b-\u0652]+/g) || []).map(lean))) if (w.length > 2 && near_.has(w)) n++; return Math.min(.8, n * .22); }, prior = b => (kind === 'quran' ? { 30053: .7, 23636: .5 }[b] : kind === 'hadith' ? { 23691: .5 }[b] : kind === 'law' ? { 13939: .45, 1214: .45, 12145: .3, 1406: .2 }[b] : { 29511: .25 }[b]) || (b === 29511 ? .15 : b === 21710 ? -.35 : 0);
  for (const [i, { c }] of near) { const e = E.get(i); if (!e || ![29511, 7028, 1214, 13939, 7312, 30053].includes(e.b)) continue; const head=e.h.split(/[ (،/]/)[0],same=baseForm(head)===baseForm(word),v=vowels(word,head);
    const noun=same&&!/^[^ ]+(?:\/| [يت]\S+(?:،| ))/.test(e.h);
    const exactEnd=bare(word).endsWith('ى')&&!bare(head).endsWith('ى') ? .65:0;

    const variant=head.includes('ّ')&&!word.includes('ّ')&&!around&&noun ? .17:0;
    const base=3-(around && VOWEL.test(word) && !noun && same && v<=0 ? .9:0)+(same ? .42:0)+(noun&&e.b===29511 ? .38:0)-variant-exactEnd-c*1.7+v*1.35+prior(e.b)
      -(deep&&!HAMZA(e.h+' '+e.r)&&!/[أؤئء]/.test(e.r+e.h) ? .9:0);
    e.s.slice(0,around?24:7).forEach((t,k)=>{
      if (t.trim().length<3 || /^\(?انظر\s*:/.test(t)) return;
      const wording=bare(t);
      const derivation=DERIVED.test(wording) ||
        /^(?:صفة مشبهة تدل على|صفة ثابتة للمفعول|اسم فاعل من|اسم مفعول من|مصدر|اسم منسوب)\s/.test(wording);
      const specialized=/اسم (?:سورة|من أسماء الله)/.test(wording) && !kind && !around;
      const mixed=around && e.b!==29511 && t.length>130 && /[.؛]/.test(t.slice(0,90));
      const concise=!around && !kind && same && e.b===7028 && bare(e.h).startsWith('ال')
        && !VOWEL.test(word) && k===0 && wording.length>=7
        && (wording.length<115 || /^ال[ء-ي]+ في ال[ء-ي]+ و/.test(wording))
        && !/^(?:الذي|التي|\(ج\)|جمع|اسم|مصدر)/.test(wording);
      const contrasted=!around && same && e.b===13939 && v>0 && /بالكسر|بالضم|بالفتح/.test(wording);
      const score=base + lexicalFit(ctx,e,noun,same,t) + (e.b===1214&&same&&!kind ? .09:0) - Math.min(k,8)*.07
        - (derivation ? 3.55:0) - (specialized ? .55:0) + touch(t.split(/[.؛﴿]/)[0])+bonus(t)
        - (mixed ? .58:0) + (concise ? .58:0) + (contrasted ? .68:0)
        - (/^[ء-ي]{5,}\.$/.test(wording) ? .65:0);
      out.push({b:e.b,p:e.p,at:e.at,h:e.h,r:e.r,text:t,score});
    });
  }
  for (const [i, s] of byRoot) { const e = E.get(i); if (!e) continue; if (e.b === 29511) continue; const c = clause(e.s[0], word); if (c) out.push({ b: e.b, p: e.p, at: e.at, h: e.h, r: e.r, text: c.text, score: (c.s - .6) * s + (!around&&e.b===1406&&baseForm(e.h)===baseForm(word)&&!VOWEL.test(word) ? .3:0) + (markedHead(c.text,word)) + prior(e.b) - .15 + touch(c.text)+bonus(c.text.split(/[؛.﴿]/)[0]) - (deep && !/[أؤئء]/.test(e.r + e.h) ? .9 : 0) }); }
  // Follow explicit, numbered dictionary references with the same vocalization. Never infer a definition from root membership.
  const links = new Map();
  for (const [i] of near) {
    const e=E.get(i);
    if (e?.b!==29511 || baseForm(e.h.split(' ')[0])!==baseForm(word) || vowels(word,e.h.split(' ')[0])<0) continue;
    for (const sense of e.s) {
      if (!/^مصدر /.test(sense)) continue;
      for(const ref of sense.slice(5).split(/\s+و|\//)){
        const verb=ref.trim().split(/[ .]/)[0];
        if(verb && /[٠-٩]/.test(verb)) links.set(verb,e.h);
      }
    }
  }
  for (const e of E.values()) {
    if (e.b!==29511) continue;
    const head=e.h.split(/[ /]/)[0];
    const linked=links.has(head);
    const plurals=/\(ج ([^،)]+)/.exec(e.h)?.[1].split(/\s+/)||[];
    const plural=plurals.some(p=>{
      const variant=p.replace(/^و(?=.)/,'');
      return skin(variant)===baseForm(word) && vowels(word,variant)>0;
    });
    if (!linked && !plural) continue;
    for (const [j,t] of e.s.slice(0,linked&&around?5:1).entries()){
      if (!t || /^(?:مصدر|انظر|اسم فاعل|اسم مفعول) /.test(bare(t))) continue;
      const related=bonus(t),sourceHead=links.get(head);
      const direct=sourceHead && vowels(word,sourceHead.split(' ')[0])>0;
      out.push({b:e.b,p:e.p,at:e.at,h:e.h,r:e.r,text:t,score:(plural?4.45:direct?4.65:3.35)+related+(related && direct ? .4 : 0)-j*.06});
    }
  }
  if (!around) preferCorroborated(out);
  const seen = [], res = [], per = new Map(); for (const o of out.sort((a, b) => b.score - a.score)) { const k = skin(o.text).slice(0, 34), head = o.b + o.h; if (seen.some(x => x.startsWith(k.slice(0, 20))) || (per.get(head) || 0) > 2) continue; seen.push(k); per.set(head, (per.get(head) || 0) + 1); res.push({ ...o, title: DICT[o.b][0], author: DICT[o.b][1] }); if (res.length >= max) break; } return res;
}
/** a sense as it is shown: its explanation, with one example at most */
export function shown(t, max = 230) { let x = t.replace(/\s+/g, ' ').replace(/^\((?:طب|حن|نت|قن|جغ|حي|فز|كم|دب|نف|سف|فق|لغ|نح|سة|قص|جر|هس|رض|فن|سق|بغ|عر|دن|فك|جو|حس|بئ|نحو|هـ|س)\)\s*/, '').replace(/\s*\((?:مج|مو|محدثة|د|مع)\)/g, '').replace(/\s*«[٠-٩]+»/g, '').replace(/\s*\(ج\)\s*/g, '، والجمع: ').trim(); const q = x.indexOf('"'); if (q > 1) { const e = /^"([^"]*?)(?:- [^"]*)?"/.exec(x.slice(q)), a = e?.[1].trim(); x = x.slice(0, q).trim().replace(/[،:]$/, '') + (a && a.length < 90 ? `: «${a}»` : ''); } if (x.length > max) { const c = x.slice(0, max), i = Math.max(c.lastIndexOf('. '), c.lastIndexOf('؛ '), c.lastIndexOf('، ')); x = c.slice(0, i > max * .5 ? i : c.lastIndexOf(' ')).trim() + ' …'; } return x; }
const KIN = /^(بن|ابن|ابو|ابي|ابا|بنت|ام|عبد|بني|ال|سيدنا|بنو)$/, TELL = /^(حدثنا|حدثني|اخبرنا|اخبرني|انبانا|عن|سمعت|قال|قالت|روي|رواه|اخرجه)$/;
const PLACE = /^(و|ف|ب|ل|ك)?(ال)?(جامع|مسجد|مدرسه|باب|نهر|جبل|وادي|مدينه|بلد|بلاد|قريه|سوق|صاحب|شارع|حي|قبيله|بنو|بني|اخبار|تاريخ|ديار|ارض)$/, NISBA = w => /^(و|ف|ب|ل|ك)?ال.{3,}ي$/.test(w);
const COMMON = new Set(`قال قالت قالوا يقول تقول قلت قيل قول قوله كان كانت كانوا يكون تكون كنت كن ليس ليست علي عليه عليها عليهم عليك علينا عليكم الي اليه اليها اليهم اليك الينا عن عنه عنها عنهم عني في فيه فيها فيهم من منه منها منهم منك منا ومن بن به بها بهم بك بنا له لها لهم لك لنا لي هو هي هم هما هن انا انت انتم نحن هذا هذه ذلك تلك هولاء اوليك ذا الذي التي الذين اللذان اللاتي ما ماذا لا لم لن لما اذا اذ لو لولا ان انه انها انهم اني انك انا انما كان كانه كما كل كلها كلهم كله بعض بعضهم بعد قبل عند عنده بين حتي ثم او ام بل قد لقد سوف غير سوي دون فوق تحت مع معه معهم معها الا اي ايضا حيث كيف متي اين هنا هناك هل يا ايها رسول الله النبي صلي وسلم رضي رحمه تعالي عز وجل سبحانه الامام الشيخ ابو ابي ابا ابن بنت ام عبد محمد احمد علي عمر عثمان بكر وهو وهي وهم فهو فهي وهذا فهذا وذلك فذلك وكان وكانت فكان وقال فقال وقد فقد ولا فلا وما فما ومن فمن وان فان واذا فاذا ولم فلم وفي وعن وعلي والي وله وبه وانه فانه ولو ولكن لكن باب كتاب فصل حديث يوم الناس رجل الرجل شيء شيا مثل نحو ذكر جاء اخر اول الاول الثاني الثالث واحد اثنان ثلاثه اربعه خمسه سته سبعه ثمانيه تسعه عشره مايه الف`.split(/\s+/).map(skin));
/** The words of a page that a reader of today is likely to stop at. What people write in their own questions is easy; a word that hardly one asker
 * in a hundred thousand has used, and that the dictionaries know, is hard. F is the shelf of fatwas, where the askers' words are counted. */
export async function hard(F, X, text, { max = 6 } = {}) {
  await Promise.all([F.open(), X.open()]); const df = (f, w) => { const i = F.find(key(f + ':' + (words(w)[0] || w)), true); return i < 0 ? 0 : F.df[i]; }, W = [...text.matchAll(/[ء-ي\u064b-\u0670]+/g)].map(m => ({ w: m[0], f: skin(m[0]), at: m.index })), seen = new Set(), L = [];
  W.forEach((x, i) => { if (x.f.length < 3 || seen.has(x.f) || COMMON.has(x.f) || COMMON.has(x.f.replace(/^[وفبلك]/, ''))) return; seen.add(x.f); const a = W[i - 1]?.f || '', b = W[i + 1]?.f || ''; if (KIN.test(a) || /^(بن|بنت)$/.test(b) || TELL.test(a) && /^(عن|بن|قال|عليه|رضي|رحمه|انه|ان|حدثنا|اخبرنا)$/.test(b) || PLACE.test(a) && /^ال/.test(x.f) || /^(و)?ال/.test(x.f) && (NISBA(a) && /^وال/.test(x.f) || NISBA(b) && /^وال/.test(b))) return; const kin = /^(و|ف|ب|ل|ك)?ال.{3,}(ي|يه|يين|يون)$/.test(x.f);
    const S = shapes(x.w).filter(y => y[1] < .75), q = Math.max(0, ...S.map(y => df('q', y[0]))), own = df('q', x.f), n = Math.max(0, ...S.map(y => df('a', y[0]))); if (kin && !X.under(x.f.replace(/^(و|ف|ب|ل|ك)?ال/, '')).length) return; const term = q > 5 && own < 30 && X.under(x.f.replace(/^(و|ف|ب|ل|ك)?ال/, '')).length > 0 && /^(و|ف|ب|ل|ك)?ال/.test(x.f); if (q > 5 && !term) return; L.push({ ...x, q, n, rank: Math.min(q, 6) * 60 + n + (term ? 260 : 0) }); });
  const out = []; for (const x of L.sort((a, b) => a.rank - b.rank).slice(0, 28)) { const around = text.slice(Math.max(0, x.at - 90), x.at + x.w.length + 90), S = await senses(X, x.w, { around, max: 4 }); if (!S.length || S[0].score < 2.3) continue; if (x.q > 5 && ![13939, 1214, 7312, 23691, 23636].includes(S[0].b)) continue; if (out.some(o => o.S[0].h === S[0].h)) continue; out.push({ word: x.w, at: x.at, around, S }); if (out.length >= max + 1) break; }
  return out.sort((a, b) => a.at - b.at);
}
/** the sense that fits the page, chosen for all the words in one call; without the decision model the likeliest is taken as it stands */
export async function fit(list, decide) {
  if (!list.length) return []; const Q = {}; if (decide) list.forEach((x, i) => { const a = x.around.replace(/\s+/g, ' ').trim(), k = a.indexOf(x.word); Q['w' + (i + 1)] = { type: 'choice', instructions: `معنى «${x.word}» في: «${a.slice(Math.max(0, k - 55), k + x.word.length + 55)}»`, criteria: Object.fromEntries([...x.S.map((s, k) => ['m' + (k + 1), shown(s.text, 75)]), ['name', 'اسم شخص أو مكان أو كتاب'], ['none', 'معنى آخر']]) }; });
  let A = null; if (Object.keys(Q).length) try { A = await decide('كلمات من صفحة في كتاب، ومعانيها في المعاجم.', Q); } catch { A = null; } const out = []; list.forEach((x, i) => { let k = 0, sure = 0; if (A && Q['w' + (i + 1)]) { const p = A['w' + (i + 1)]?.probabilities || {}, best = Object.entries(p).sort((a, b) => b[1] - a[1])[0]; if (!best || !/^m/.test(best[0]) || best[1] < .36) return; k = +best[0].slice(1) - 1; sure = best[1]; } const s = x.S[k]; if (s) out.push({ word: x.word, pos: x.at, sure, ...s, text: shown(s.text) }); }); return out;
}
