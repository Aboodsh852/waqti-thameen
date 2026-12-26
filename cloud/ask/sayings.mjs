import { excluded, ready } from './ready.mjs';
// Did he say it, who said it, and where does it stand? A saying, a line of verse or a hadith is found by its own words in all the books
// and proven word by word. No model is asked, so nothing here is guessed and nothing is paid for.
import { plain, words } from './shelf.mjs';

export const tokens = t => (plain(t).replace(/ء/g, '').match(/[ء-ي]+/g) || []), one = w => w === 'ابي' || w === 'ابا' ? 'ابو' : w === 'ابن' ? 'بن' : w;
const WEAK = new Set(tokens('من في على عن الى إلى ان أن إن ما لا لم لن هو هي هم و او أو ثم قد كان يكون هذا هذه ذلك التي الذي به له لها فيه الا إلا اذا إذا كل بين مع بعد قبل عند حتى لو بل اي أي ليس يا')), NOT = new Set(tokens('لا لم لن ليس ليست غير ما بلا ولا فلا'));
const bare = w => w.replace(/^(و|ف)(?=ال|[ء-ي]{3})/, '');

// ---------------------------------------------------------------- the men and women whom readers ask about, under the names the books give them
export const FOLK = `النبي ﷺ|رسول الله|النبي|الرسول|المصطفى|نبينا
أبو بكر الصديق|أبو بكر|الصديق
عمر بن الخطاب|عمر|الفاروق|أمير المؤمنين عمر
عثمان بن عفان|عثمان
علي بن أبي طالب|علي|أمير المؤمنين علي|أبو الحسن علي
ابن مسعود|عبد الله بن مسعود
ابن عباس|عبد الله بن عباس
ابن عمر|عبد الله بن عمر
أبو هريرة
أبو الدرداء
أبو ذر
معاذ بن جبل|معاذ
حذيفة بن اليمان|حذيفة
سلمان الفارسي|سلمان
عائشة|أم المؤمنين عائشة
معاوية بن أبي سفيان|معاوية
عمرو بن العاص
خالد بن الوليد
الحسن بن علي
الحسين بن علي
الحسن البصري|الحسن
سعيد بن المسيب|ابن المسيب
محمد بن سيرين|ابن سيرين
عمر بن عبد العزيز
الأحنف بن قيس|الأحنف
الفضيل بن عياض|الفضيل|فضيل بن عياض
سفيان الثوري|الثوري|سفيان
سفيان بن عيينة|ابن عيينة
عبد الله بن المبارك|ابن المبارك
الأوزاعي
إبراهيم بن أدهم
إبراهيم النخعي|النخعي
مالك بن دينار
وهب بن منبه
لقمان الحكيم|لقمان
أبو حنيفة|أبي حنيفة|النعمان بن ثابت
مالك بن أنس|مالك|الإمام مالك
الشافعي|محمد بن إدريس|محمد بن إدريس الشافعي
أحمد بن حنبل|أحمد|أبو عبد الله أحمد|الإمام أحمد
إسحاق بن راهويه
يحيى بن معين|ابن معين
يحيى بن معاذ|يحيى بن معاذ الرازي
بشر الحافي|بشر بن الحارث
الجنيد|أبو القاسم الجنيد
سهل التستري|سهل بن عبد الله|سهل بن عبد الله التستري
البخاري
مسلم بن الحجاج
الجاحظ
ابن المقفع
ابن حزم|أبو محمد بن حزم
ابن عبد البر
الغزالي|أبو حامد الغزالي|أبو حامد
ابن عقيل|أبو الوفاء بن عقيل|أبو الوفاء ابن عقيل
ابن الجوزي|أبو الفرج بن الجوزي
ابن قدامة
النووي|محيي الدين النووي
العز بن عبد السلام|ابن عبد السلام|عز الدين بن عبد السلام
ابن تيمية|شيخ الإسلام|شيخ الإسلام ابن تيمية|تقي الدين بن تيمية|أبو العباس بن تيمية
ابن القيم|ابن قيم الجوزية|شمس الدين بن القيم
الذهبي
ابن كثير
ابن رجب
ابن خلدون
الشاطبي
ابن حجر|الحافظ ابن حجر|ابن حجر العسقلاني
السيوطي
ابن عطاء الله|ابن عطاء الله السكندري
الشوكاني
محمد بن عبد الوهاب
ابن باز
ابن عثيمين|العثيمين
الألباني
الشعراوي
علي الطنطاوي|الطنطاوي
ابن سينا
الماوردي
الأصمعي
الخليل بن أحمد|الخليل
سيبويه
المتنبي|أبو الطيب|أبو الطيب المتنبي|أحمد بن الحسين
أبو تمام|حبيب بن أوس|الطائي
البحتري
أبو العتاهية
أبو نواس|الحسن بن هانئ
أبو العلاء المعري|المعري|أبو العلاء
أبو فراس الحمداني|أبو فراس
ابن الرومي
بشار بن برد|بشار
جرير
الفرزدق
الأخطل
حسان بن ثابت|حسان
كعب بن زهير
زهير بن أبي سلمى|زهير
امرؤ القيس|امرئ القيس|امرأ القيس
عنترة|عنترة بن شداد
طرفة بن العبد|طرفة
لبيد بن ربيعة|لبيد
النابغة الذبياني|النابغة
الأعشى
الحطيئة
قيس بن الملوح|مجنون ليلى|المجنون
أبو الأسود الدؤلي|أبو الأسود
محمود الوراق
أبو الفتح البستي|البستي
صالح بن عبد القدوس
ابن الوردي
أحمد شوقي|شوقي|أمير الشعراء
حافظ إبراهيم
أبو القاسم الشابي|الشابي
إيليا أبو ماضي
معروف الرصافي|الرصافي
محمود سامي البارودي|البارودي
مصطفى صادق الرافعي|الرافعي الأديب
المنفلوطي
عباس محمود العقاد|العقاد
محمد إقبال
مالك بن نبي
أكثم بن صيفي
قس بن ساعدة|قس بن ساعدة الإيادي
الحجاج بن يوسف|الحجاج
عبد الله بن عمرو بن العاص|عبد الله بن عمرو
أنس بن مالك
جابر بن عبد الله
أبو سعيد الخدري
جعفر الصادق|جعفر بن محمد
مالك بن دينار
ذو النون المصري|ذو النون
أبو سليمان الداراني
الربيع بن خثيم
مطرف بن عبد الله|مطرف
قتادة
مجاهد
عطاء بن أبي رباح|عطاء
طاووس
الزهري|ابن شهاب
وكيع بن الجراح|وكيع
أيوب السختياني
بلال بن سعد
ميمون بن مهران
ابن خفاجة
أبو البقاء الرندي
البوصيري
ابن الفارض
الحلاج
رابعة العدوية|رابعة
ابن المعتز
الشريف الرضي
دعبل|دعبل الخزاعي
كثير عزة
جميل بثينة
عمر بن أبي ربيعة
الخنساء
عمرو بن كلثوم
الحارث بن حلزة
الطغرائي
ابن زيدون
ابن نباتة
صفي الدين الحلي`.split('\n').map(l => { const n = l.split('|'); return { name: n[0], keys: n.map(x => tokens(x).map(one).join(' ')).sort((a, b) => b.length - a.length) }; });
const HONOR = /^(الامام|الشيخ|العلامه|الحافظ|القاضي|الصحابي|سيدنا|سيدي|الخليفه|امير|المومنين|الاستاذ|الدكتور|الشاعر|الفقيه|المحدث|الحكيم|شيخنا|الصديق|الصديقه|الفاروق|ام المومنين)$/;
/** the person a name means: one of the known ones, or the name itself */
export function person(name) {
  let t = tokens(name).map(one); while (t.length > 1 && HONOR.test(t[0]) && !FOLK.some(p => p.keys.some(k => (t.join(' ') + ' ').startsWith(k + ' ')))) t = t.slice(1); const s = t.join(' '); if (!s) return null;
  let best = null; for (const p of FOLK) for (const k of p.keys) if (s === k || s.startsWith(k + ' ')) { if (!best || k.length > best.k.length) best = { p, k }; break; }
  return best ? best.p : { name: name.trim(), keys: [s], loose: true };
}

// ---------------------------------------------------------------- what the reader asks
const strip = s => s.replace(/[\u064b-\u065f\u0670\u0640]/g, '').replace(/\s+/g, ' ').trim(), TAIL = /\s*(؟|\?|هل (هو|هذا|هذه|هي)?\s*(صحيح|ثابت|حديث|يصح|صحيحة|ثابتة).*|وهل .*|أم لا.*|فعلا|حقا|وما صحته.*|وما معناه.*|رحمه الله|من قائله.*|لمن.*|ومن قائله.*|وأين.*)+\s*$/;
const trim = s => { let t = s.replace(/^[\s:،.«"“”»()\-–]+/, ''), was; do { was = t; t = t.replace(TAIL, '').replace(/[\s:،.؟?«"“”»()\-–]+$/, ''); } while (t !== was); return t; };
const SAY = '(?:قال|قالت|يقول|يقال|قول|قولهم|كلام|كلمة|مقولة|عبارة|حكمة|مثل|بيت|بيت الشعر|البيت|أبيات|الأبيات|شعر|قصيدة)';
/** { text, who, ask } where ask is said (did he say it?), who (who said it?), grade (is this hadith sound?) or where; null when no saying is asked about */
export function saying(q0) {
  const q = strip(q0), inner = (/[«"“﴿{]([^»"”﴾}]{5,420})[»"”﴾}]/.exec(q) || [])[1], out = (ask, text, who = '') => { text = trim(inner || text || ''); const n = tokens(text).length; if (ask === 'said' && /^(النبي|الرسول|رسول الله|المصطفى|سيدنا محمد|محمد ﷺ|محمد صلى)/.test(trim(who))) { ask = 'grade'; who = ''; } return n >= 3 && n <= 90 || n === 2 && (inner || /:/.test(q) && ask === 'grade') ? { ask, text, who: trim(who) } : null; };
  let m;
  if (/(معنى|شرح|تفسير|المقصود|المراد|إعراب|اعراب)\s/.test(q) && !/(من قائل|من القائل|صحة|يصح|هل قال)/.test(q)) return null;
  if ((m = /^(.{8,}?)\s*[،؟?:.]*\s*هل\s+(?:هذا|هو|هذه)?\s*(?:ال)?حديث(?:\s+(?:صحيح|ثابت|يصح|ضعيف|موضوع|نبوي))?\s*[؟?]?$/.exec(q))) return out('grade', m[1]);
  if ((m = /^(?:هل|ما|ما هي|كيف|أريد|اريد|ما مدى)?\s*(?:صح|يصح|ثبت|يثبت|صحة|درجة|حكم|تخريج|حال|مدى صحة)\s+(?:هذا\s+)?(?:ال)?حديث\s*:?\s*(.*)$/.exec(q)) || (m = /^هل\s+(?:ال)?حديث\s*:?\s*(.+?)\s*(?:صحيح|ثابت|يصح|ضعيف|موضوع|حسن)/.exec(q)) || (m = /^(?:ال)?حديث\s*:?\s*(.+?)\s*(?:هل (?:هو|هذا)?\s*(?:صحيح|يصح|ثابت)|ما صحته|ما درجته)/.exec(q)) || inner && (m = /حديث/.exec(q)) && /(صح|ثبت|ضعيف|موضوع|درجة|تخريج)/.test(q)) return out('grade', m[1]);
  if (inner && /^هل\s.*\s(حديث|من كلام النبي|من قول النبي)/.test(q)) return out('grade', inner);
  if ((m = new RegExp(`^(?:من|مين)\\s+(?:هو\\s+)?(?:ال)?(?:قائل|القائل|قال|قالها|صاحب|شاعر|الشاعر الذي قال|الذي قال|أول من قال)\\s*(?:هذه?\\s+)?(?:ال)?(?:${SAY}\\s+)?:?\\s*(.+)$`).exec(q)) || (m = /^لمن\s+(?:هذا|هذه|تنسب|ينسب|يعود)?\s*(?:ال)?(?:بيت|قول|القول|البيت|الأبيات|المقولة|الشعر|الحكمة|قصيدة|القصيدة)?\s*:?\s*(.+)$/.exec(q)) || inner && (m = /(من قال|من القائل|من قائل|قائله|قائلها|لمن هذا|لمن هذه|من صاحب)/.exec(q))) return out('who', m[1]);
  // «is it better: this or that» and «may we say: …» are no sayings: either somebody is said to have said it, or somebody known is named
  if ((m = /^(?:هل\s|أ(?=\s|قال|حقا|صح|ثبت|ورد))\s*(?:حقا|فعلا|صحيح أن|ثبت أن|ثبت عن|صح عن|صح أن|ورد عن|ورد أن|يصح عن|كان)?\s*(?:قال|كان يقول|ذكر)?\s*(.{2,40}?)\s*(?:قال|أنه قال|انه قال|قوله|قال قوله|كان يقول|أنه كان يقول|يقول)?\s*:\s*(.+)$/.exec(q)) && (/(^|\s)(أ?قال|قالت|قوله|كان يقول|ذكر|ثبت عن|صح عن|ورد عن|يصح عن)(\s|$)|^\s*كان .+ يقول/.test(q.split(':')[0].replace(/^هل\s+/, ' ')) || person(m[1]) && !person(m[1]).loose)) return out('said', m[2], m[1].replace(/\s*(أنه|انه|قال|كان|يقول)\s*$/g, ''));
  if ((m = /^(?:هل|أ)\s*(?:حقا\s+|فعلا\s+)?(?:قال|ورد عن|ثبت عن|صح عن)\s+(.+)$/.exec(q))) { const t = m[1], w = t.split(' '); for (let n = Math.min(6, w.length - 3); n > 0; n--) { const p = person(w.slice(0, n).join(' ')); if (p && !p.loose && p.keys.some(k => tokens(w.slice(0, n).join(' ')).map(one).filter(x => !HONOR.test(x)).join(' ') === k || tokens(w.slice(0, n).join(' ')).map(one).join(' ') === k)) return out('said', w.slice(n).join(' ').replace(/^(أنه قال|إن|أن|قوله|رحمه الله|رضي الله عنه|رضي الله عنها)\s*:?\s*/, ''), w.slice(0, n).join(' ')); } if (inner) return out('said', inner, t.split(/[«"“:]/)[0]); }
  if ((m = /^(?:أين|في أي كتاب|في أي الكتب|ما مصدر|ما أصل)\s+(?:ورد|ورد فيه|جاء|جاءت|وردت|ذكر|ذكرت|نجد|يوجد)?\s*(?:هذا |هذه )?(?:ال)?(?:قول|عبارة|مقولة|مثل|بيت|حكمة|جملة)?\s*:?\s*(.+)$/.exec(q)) && (inner || /:/.test(q))) return out('where', m[1].split(':').at(-1));
  if (inner && /(هل قال|قاله|من كلام|ينسب|تنسب|منسوب|نسبة|مقولة|قائل)/.test(q)) { const w = /(?:إلى|الى|ل|كلام|قال)\s*(.{3,30}?)\s*(?:[:«"“]|$)/.exec(q.replace(inner, '')); return out(w ? 'said' : 'who', inner, w?.[1] || ''); }
  return null;
}

// ---------------------------------------------------------------- finding it
/** the places in some books alone: those whose title passes, or whose numbers are given */
export async function inside(B, text, title, { least = .86, most = 60 } = {}) {
  await B.open(); const ids = title instanceof RegExp ? new Set(Object.keys(B.names).filter(b => title.test(B.names[b][0])).map(Number)) : new Set(title), Q = tokens(text), known = [...new Set(Q.filter(w => w.length > 2 && !WEAK.has(w)))].slice(0, 5); if (!known.length || known.length < 2 && Q.length < 2) return [];
  const f = await B.look([known.map(w => [w])], () => most, { only: ids }), R = await B.read([...f.values()].flat().sort((a, b) => b[1] - a[1]).slice(0, 220).map(x => x[0])), out = []; for (const x of R) { const h = align(Q, x.text + (x.after ? ' ' + x.after.text : '')); if (h && h.score >= least) out.push({ ...x, ...h, ...B.about(x.b) }); } return out.sort((a, b) => b.score - a.score);
}
// al-Albani gathered the sound and the weak in books apart: to stand in one of them is his verdict on the words themselves
const SOUND = new Set([10757, 171, 1147, 25881, 9442]), WEAKER = new Set([1663, 179, 1148, 1216, 5914, 12762]);
/** the hadith that an entry of such a book gives: from its number, or from the opening of the quotation, to its close */
const entry = x => { const left = x.whole.slice(0, x.a), right = x.whole.slice(x.z), a = Math.max(left.lastIndexOf('"'), left.lastIndexOf('«'), left.lastIndexOf('“'), left.lastIndexOf('\n'), (/[٠-٩]+\s*[-–]\s*(?![\s\S]*[٠-٩]+\s*[-–]\s)/.exec(left) || { index: -1 }).index), z = right.search(/["»”\n]/); return tokens(x.whole.slice(Math.max(0, a), x.z + (z < 0 ? Math.min(400, right.length) : z))).length; };
/** { good, weak, firm }: his verdict on these very words. Where the words stand also inside a longer hadith that he calls weak, the entry that is nearest to them speaks */
export async function albani(B, text) {
  const L = await inside(B, text, [...SOUND, ...WEAKER], { least: .9, most: 26 }), Q = tokens(text).length; for (const x of L) x.cover = Math.min(1, Q / Math.max(Q, entry(x))); const own = L.filter(x => { const before = x.whole.slice(Math.max(0, x.a - 46), x.a); return x.b !== 9442 && x.b !== 12762 || /[٠-٩]+\s*[-–]\s*["«“(]?\s*[^٠-٩]{0,30}$/.test(before); }), side = set => { const seen = new Set(); return own.filter(x => set.has(x.b)).sort((a, b) => b.cover - a.cover || b.score - a.score).filter(x => !seen.has(x.b) && seen.add(x.b)); };
  const good = side(SOUND), weak = side(WEAKER), g = good[0]?.cover || 0, w = weak[0]?.cover || 0; return { good, weak, firm: g && g >= w + .12 ? 'good' : w && w >= g + .12 ? 'weak' : g && !w ? 'good' : w && !g ? 'weak' : '' };
}
/** the places of a saying: each with how nearly it says the same, its own words, who it is given to, and what is said of its soundness */
export async function places(B, text, { most = 150, least = .72 } = {}) {
  await B.open(); const Q = tokens(text), strong = [...new Set(Q.filter(w => w.length > 2 && !WEAK.has(w)))], seen_ = await B.counts(strong), df = new Map(strong.map((w, i) => [w, seen_[i]])), known = strong.filter(w => df.get(w) > 2).sort((a, b) => df.get(a) - df.get(b));
  if (known.length < 2 && Q.length < 4) return []; const way = L => L.map(w => [w]), half = Q.length >> 1, inHalf = h => known.filter(w => { const i = Q.indexOf(w); return h ? i >= half : i < half; }).slice(0, 4), ways = [way(known.slice(0, 5))]; if (known.length > 7) for (const h of [0, 1]) { const L = inHalf(h); if (L.length > 2) ways.push(way(L)); }
  const found = await B.look(ways, () => 26), L = [...found.values()].flat().sort((x, y) => y[1] - x[1]).slice(0, most), R = await B.read(L.map(x => x[0])), out = [];
  for (const x of R) { const h = align(Q, x.text + (x.after ? ' ' + x.after.text : '')); if (h && h.score >= least) out.push({ ...x, ...h, ...B.about(x.b) }); }
  return out.sort((x, y) => y.score - x.score);
}
const same = (a, b) => a === b || bare(a) === bare(b) || a.length > 3 && b.length > 3 && (words(a)[0] || a) === (words(b)[0] || b) && !/^(لا|لم|لن)$/.test(a);
/** the stretch of a text that says the same: the longest common run of words, a few words more or less let pass */
export function align(Q, text) {
  const P = []; for (const m of text.matchAll(/[\u0621-\u064a\u064b-\u065f\u0670\u0640]+/g)) { const w = tokens(m[0])[0]; if (w) P.push({ w, a: m.index, z: m.index + m[0].length }); } const n = Q.length, wt = Q.map(w => WEAK.has(w) ? .3 : 1), all = wt.reduce((a, b) => a + b, 0), size = Math.ceil(n * 1.45) + 3; let best = null;
  const firsts = Q.slice(0, Math.min(4, n)); for (let i = 0; i < P.length; i++) { const k = firsts.findIndex(w => same(w, P[i].w)); if (k < 0) continue; const W = P.slice(i, i + size), D = Array.from({ length: n + 1 }, () => new Float32Array(W.length + 1)); for (let a = 1; a <= n; a++) for (let b = 1; b <= W.length; b++) D[a][b] = same(Q[a - 1], W[b - 1].w) ? D[a - 1][b - 1] + wt[a - 1] : Math.max(D[a - 1][b], D[a][b - 1]);
    let e = W.length; while (e > 1 && D[n][e - 1] === D[n][W.length]) e--; const got = D[n][e] / all; if (got < .55) continue; const spare = Math.max(0, e - n) / n, score = got - Math.min(.16, spare * .25); if (!best || score > best.score + 1e-6) best = { score, from: i, to: i + e - 1, got }; if (best.score > .995) break; }
  if (!best) return null; const run = P.slice(best.from, best.to + 1).map(x => x.w), no = L => L.filter(w => NOT.has(w)).length; const exact = run.length === n && run.every((w, i) => w === Q[i] || /^[وف]ال/.test(w) && w.slice(1)===Q[i] || /^[وف]ال/.test(Q[i]) && Q[i].slice(1)===w); if (!exact && no(run) !== no(Q)) best.score -= .12;
  return { score: best.score, exact, a: P[best.from].a, z: P[best.to].z, whole: text, lead: P.slice(Math.max(0, best.from - 70), best.from).map(x => x.w), tail: text.slice(P[best.to].z, P[best.to].z + 420) };
}
/** who the words are given to: the nearest speaker before them, else the man whose life the chapter tells */
const VERB = /^(و|ف|ك|ل|ب)?(قال|قالت|يقول|تقول|قول|انشد|انشدني|انشدنا|انشا|كلام|كتب|يروي|روي|قيل|يقال)$/;
const JOIN = /^(بن|ابو|عبد|بنت|ام|ال|الي)$/;
/** the last known name in a run of words. «علي» is also the word «على», and one name may be a part of another: «أنس بن مالك» is not Malik */
const named = (L, from, to) => { const W = L.slice(Math.max(0, from), to); let best = null; for (const p of FOLK) for (const k of p.keys) { const K = k.split(' '), n = K.length; for (let i = W.length - n; i >= 0; i--) { if (best && (i < best.i || i === best.i && n <= best.n)) break; if (!K.every((w, j) => W[i + j] === w)) continue; if (n === 1 && (JOIN.test(W[i - 1] || '') || W[i + 1] === 'بن')) continue; if (k === 'علي' && !(/^(رضي|كرم|عليه|رضوان)$/.test(W[i + 1] || '') || i === W.length - 1 && VERB.test(W[i - 1] || ''))) continue; best = { p, k, i, n }; break; } } return best; };
export function speaker(x) {
  const L = x.lead.map(one), text = L.join(' '), hit = (from, to) => named(L, from, to);
  // «it is of the words of so-and-so»: a scholar who speaks of the saying itself is the best witness
  const T = tokens(x.tail).map(one).slice(0, 34), of = T.findIndex((w, i) => /^(كلام|قول|حكم|حكمه)$/.test(w) && /^(من|هو|هذا)$/.test(T[i - 1] || '') || /^(يحكي|يروي|ينسب|منسوب|ينسبونه|نسبه|عزاه|يعزي|يوثر)$/.test(w)); if (of >= 0) { const p = named(T, of + 1, of + 9); if (p) return { ...p.p, sure: true, told: true }; }
  for (let i = L.length - 1, seen = 0; i >= Math.max(0, L.length - 42) && seen < 3; i--) if (VERB.test(L[i])) {
    if (/قيل|يقال/.test(L[i]) && i >= L.length - 3) return { none: true }; seen++;
    const after = hit(i + 1, L.length), before = hit(i - 7, i); if (after) return { ...after.p, sure: true }; if (before && i >= L.length - 6) return { ...before.p, sure: true };
    const raw = L.slice(i + 1, i + 6); if (raw.length > 1 && raw.length < 5 && i + 1 + raw.length >= L.length - 1) { const stop = raw.findIndex(w => /^(رحمه|رضي|في|لما|عن|ان|انه|له|لي|لهم|عليه|اذا|من|لابنه|لرجل|صلي|هو|هذا)$/.test(w)), name = (stop < 0 ? raw : raw.slice(0, stop)).join(' '); if (name.length > 4) return { name, raw: true }; }
  }
  const head = tokens(x.head || '').map(one).join(' '); for (const p of FOLK) for (const k of p.keys) if (k.includes(' ') && (' ' + head + ' ').includes(' ' + k + ' ')) return { ...p, head: true }; const far = hit(0, L.length); return far ? { ...far.p, far: true } : { none: true, text };
}
const GRADES = [['sound', /(متفق عليه|(رواه|اخرجه|خرجه|في) (البخاري|مسلم|الشيخان|الصحيحين)|في الصحيح(?![ء-ي]))/], ['good', /(اسناده صحيح|سنده صحيح|حديث صحيح|حسن صحيح|صححه|وصححه|حديث حسن|اسناده حسن|سنده حسن|حسنه|وحسنه|صحيح الاسناد)/], ['none', /(لا اصل له|ليس له اصل|لا اصل لها|موضوع|مكذوب|كذب|باطل|ليس بحديث|لا يعرف له|ليس من كلام النبي|ليس حديثا|لم اجد له اصلا|لا يصح عن النبي|لا يصح مرفوعا)/], ['weak', /((?:حديث|اسناده|سنده|بسند|باسناد|فهو|وهو|هو|انه|اسناد|الجامع|سلسله) ضعيف|ضعيف (?:جدا|الاسناد|لا |لضعف|كما|لان|من|مرسل)|^[^ء-ي]*ضعيف(?![ء-ي])|لا يصح|لم يصح|لا يثبت|غير ثابت|ضعفه|وضعفه|حديث منكر|منكر جدا|حديث واه|فيه متروك|لم يثبت)/]];
/** what the book itself says of its soundness, in the words that follow the saying before another saying begins */
export function graded(x) {
  let t = x.tail; const next = t.search(/[«"“﴿]/); if (next > 25) t = t.slice(0, next); const s = strip(plain(t)).slice(0, 260), before = x.lead.slice(-14).join(' '); let best = null; for (const [k, r] of GRADES) { const m = r.exec(s); if (m && (!best || m.index < best.at)) best = { k, at: m.index }; }
  const m = !best && /(لا يصح|لا اصل له|موضوع|باطل|ضعيف|ليس بحديث|حديث صحيح)\W*$/.exec(before); if (m) return { k: /صحيح/.test(m[1]) ? 'good' : /ضعيف|لا يصح/.test(m[1]) ? 'weak' : 'none' }; return best && best.at < 210 ? best : null;
}

// ---------------------------------------------------------------- the answer: set sentences, filled with what was counted
const ar = n => String(n).replace(/\d/g, d => '٠١٢٣٤٥٦٧٨٩'[d]), big = n => ar(String(n).replace(/\B(?=(\d{3})+$)/g, '٬'));
export const booksIn = n => n === 1 ? 'كتاب واحد' : n === 2 ? 'كتابين' : n < 11 ? `${ar(n)} كتب` : n % 100 > 10 || n < 100 ? `${big(n)} كتابًا` : `${big(n)} كتاب`;
/** the words of a book around the saying: who told it before, what was said of it after, never a torn sentence without its dots */
export function around(x, { before = 130, after = 150, reach = 0 } = {}) {
  const t = x.whole.replace(/\n/g, ' '), from = t.slice(0, x.a), to = t.slice(x.z); let a = Math.max(0, x.a - before), z = Math.min(t.length, x.z + after);
  const stop = [...from.slice(a).matchAll(/[.؟!؛]\s+/g)].at(-1); if (stop && x.a - (a + stop.index + stop[0].length) > 14) a += stop.index + stop[0].length; else if (a > 0) a = t.indexOf(' ', a) + 1;
  const end = /[.؟!؛](?=\s|$)/.exec(to.slice(reach, Math.max(after, reach + 60))); if (end) z = x.z + reach + end.index + 1; else if (z < t.length) z = t.lastIndexOf(' ', z); return (a > 0 && !/[.؟!؛:]\s*$/.test(t.slice(0, a)) ? '… ' : '') + t.slice(a, z).replace(/\s+/g, ' ').trim() + (z < t.length && !/[.؟!؛»"]$/.test(t.slice(0, z).trim()) ? ' …' : '');
}
/** «للشافعي»، «ليحيى بن معاذ» */
const to = name => name.startsWith('ال') && !/^الله/.test(name) ? 'لل' + name.slice(2) : 'ل' + name;
const TWO = [735, 1376, 711], YEAR = x => x.died || 9999;
/** the whole of it. fatwas(text) may bring what the fatwas say of the same saying; place(x) and clean(title) write a source as the other answers do */
export async function verify(B, ask, { cite }) {
  const all = await places(B, ask.text), seen = new Set(), P = []; for (const x of all.filter(x=>!excluded(x.title+' '+x.author+' '+x.text)&&!ready(x)).sort((a, b) => (b.exact - a.exact) || b.score - a.score)) if (!seen.has(x.b)) { seen.add(x.b); x.by = speaker(x); P.push(x); }
  // Close variants can locate a passage. They cannot add votes for its speaker.
  if(ask.ask!=='grade'&&P.some(x=>x.exact)) {
    const firstVariant=P.findIndex(x=>!x.exact);
    if(firstVariant>=0)P.length=firstVariant;
  }
  const n = P.length, stats = { books: B.count, of: { books: B.count } }, near = n && P[0].score < .93, base = { kind: 'saying', ask: ask.ask, saying: ask.text, who: ask.who || '', places: n, stats };
  const src = x => cite(x, around(x)), old = [...P].sort((a, b) => YEAR(a) - YEAR(b)), firm = x => !x.by.none && !x.by.far && !x.by.raw, votes = new Map(); for (const x of P) if (firm(x)) votes.set(x.by.name, (votes.get(x.by.name) || 0) + 1); // one book alone is no witness for the Prophet ﷺ, and hardly one for any man: it is mentioned, never counted
  const alone = [...votes].filter(x => x[1] < 2).map(x => x[0]); if (votes.get('النبي ﷺ') === 1) votes.delete('النبي ﷺ'); const top = [...votes].sort((a, b) => b[1] - a[1]), count = name => P.filter(x => firm(x) && x.by.name === name), list = (L, k = 5) => L.slice(0, k).map(x => ({ text: '', kind: 'place', cites: [src(x)] }));
  const wide = near ? ' بلفظ قريب مما كتبت' : '';
  if (!n) return { ...base, level: 'absent', lead: `لم نجد ${ask.ask === 'grade' ? 'هذا اللفظ' : 'هذا القول'} في ${booksIn(B.count)}${ask.who ? `، لا عن ${ask.who} ولا عن غيره` : ''}.`, note: ask.ask === 'grade' ? 'لا يُنسب إلى النبي ﷺ ما لا يُعرف له أصل في الكتب. وقد يكون في كتاب ليس في المكتبة.' : 'هذا لا يقطع بأنه لم يُقل، لكن لا تنسبه إلى أحد بلا مصدر.', from: null, points: [] };
  if (ask.ask === 'grade') {
    const [two0, alb] = await Promise.all([inside(B, ask.text, TWO), albani(B, ask.text).catch(() => ({ good: [], weak: [] }))]), two = two0.sort((a, b) => /البخاري/.test(b.title) - /البخاري/.test(a.title)), said = P.map(x => ({ x, g: graded(x) })).filter(y => y.g), c = k => said.filter(y => k.includes(y.g.k)).length, yes = c(['sound', 'good']), no = c(['none', 'weak']), of = yes + no;
    const show = L => L.sort((a, b) => (a.g.at ?? 0) - (b.g.at ?? 0)).slice(0, 5).map(y => ({ text: '', kind: 'grade', cites: [cite(y.x, around(y.x, { before: y.g.at === undefined ? 110 : 40, after: 230, reach: y.g.at || 0 }))] }));
    if (two.length) { const both = two.some(x => /البخاري/.test(x.title)) && two.some(x => /مسلم/.test(x.title)); return { ...base, level: 'sure', verdict: 'sound', lead: `حديث صحيح${wide}، ${both ? 'رواه البخاري ومسلم في صحيحيهما' : `رواه ${/البخاري/.test(two[0].title) ? 'البخاري' : 'مسلم'} في صحيحه`}.`, from: src(two[0]), points: list(old.filter(x => x !== two[0]), 4) }; }
    if (alb.good.length || alb.weak.length) {
      const G = alb.good.filter(x => x.cover > .45 || !alb.weak.length), W = alb.weak.filter(x => x.cover > .45 || !alb.good.length), firm = alb.firm; const name = L => [...new Set(L.map(x => `«${x.title.replace(/ وزيادته| وشيء من فقهها وفوائدها| والموضوعة وأثرها السيئ في الأمة| ط غراس| - الأم/g, '')}»`))].slice(0, 2).join(' و');
      if (firm) { const L = firm === 'good' ? G : W, other = said.filter(y => (['none', 'weak'].includes(y.g.k)) === (firm === 'good')).length; return { ...base, level: 'sure', verdict: firm, by: 'الألباني', lead: firm === 'good' ? `حديث ثابت عند الألباني${wide}: أورده في ${name(L)}.` : `حديث ضعيف${wide}: ضعّفه الألباني في ${name(L)}.`, from: cite(L[0], around(L[0], { before: 40, after: 230, reach: 60 })), points: [...L.slice(1, 3).map(x => ({ text: '', kind: 'grade', cites: [cite(x, around(x, { before: 40, after: 230, reach: 60 }))] })), ...show(said)].slice(0, 6), split: other >= 2 }; }
    }
    if (of >= 3 && Math.max(yes, no) / of >= .75) { const bad = no > yes, none = c(['none']); return { ...base, level: 'sure', verdict: bad ? none * 2 >= no ? 'none' : 'weak' : 'good', lead: bad ? `${none * 2 >= no ? 'لا يصح حديثًا عن النبي ﷺ' : 'ضعّفه العلماء'}: هذا قول ${ar(no)} من ${ar(of)} ممن وجدنا كلامهم فيه.` : `قبِله العلماء بين صحيح وحسن: هذا قول ${ar(yes)} من ${ar(of)} ممن وجدنا كلامهم فيه.`, from: null, points: show(said.filter(y => (['none', 'weak'].includes(y.g.k)) === bad)), split: Math.min(yes, no) > 0 }; }
    if (of && !(yes && no)) return { ...base, level: of > 1 ? 'sure' : 'near', verdict: no ? c(['none']) ? 'none' : 'weak' : 'good', lead: no ? `لا يثبت: ${of === 1 ? 'وجدنا فيه حكمًا واحدًا لأهل العلم، وهو على أنه لا يصح' : `كل ما وجدنا من أحكام العلماء فيه (${ar(of)}) على أنه لا يصح`}.` : `${of === 1 ? 'وجدنا فيه حكمًا واحدًا لأهل العلم، وهو على قبوله' : `كل ما وجدنا من أحكام العلماء فيه (${ar(of)}) على قبوله`}.`, from: null, points: [...show(said), ...list(old, 2)] };
    return { ...base, level: 'open', lead: of ? 'اختلف كلام العلماء في ثبوته.' : `ورد في ${booksIn(n)}، ولم نجد في هذه المواضع حكمًا على سنده.`, from: src(old[0]), points: [...show(said), ...list(old, 3)] };
  }
  // A paraphrase is a lead for reading, never a signature.
  if(!P.some(x=>x.exact))return {...base,level:'near',verdict:'places',saying:'',name:'',lead:'هذه أقرب الألفاظ التي وجدتها. لا أستطيع إثبات القائل من التشابه وحده.',from:src(P[0]),points:list(P.slice(1))};
  const doubts = P.map(x => ({ x, g: graded(x) })).filter(y => y.g && ['none', 'weak'].includes(y.g.k)).slice(0, 3).map(y => ({ text: '', kind: 'grade', cites: [cite(y.x, around(y.x, { before: y.g.at === undefined ? 110 : 40, after: 210, reach: y.g.at || 0 }))] })), told = new Map(); for (const x of P) if (x.by.told) told.set(x.by.name, (told.get(x.by.name) || 0) + 1);
  if (ask.ask === 'said') {
    const who = person(ask.who), mine = who ? P.filter(x => x.by.name === who.name && !x.by.far || who.loose && !x.by.none && who.keys.some(k => tokens(x.by.name || '').map(one).join(' ').includes(k))) : [], far = who ? P.filter(x => x.by.far && x.by.name === who.name) : [], other = top.filter(([k]) => k !== who?.name)[0];
    // a man may be named in the books in a way the list does not know: his own name is looked for before the saying
    const loose = !mine.length && who ? P.filter(x => { const s = ' ' + x.lead.map(one).join(' ') + ' '; return who.keys.some(k => k.length > 3 && k !== 'علي' && s.includes(' ' + k + ' ')); }) : [], M = mine.length ? mine : loose, first = [...M].sort((a, b) => YEAR(a) - YEAR(b));
    if (M.length && !(other && other[1] >= 4 * M.length && other[1] > 3)) return { ...base, level: 'sure', verdict: 'said', lead: `نعم، نسبه إلى ${ask.who} ${booksIn(M.length).replace(/^كتابين$/, 'كتابان')} من كتب المكتبة${wide}.`, note: other && other[1] >= Math.max(3, M.length / 2) ? `ونسبته كتب أخرى إلى ${other[0]}.` : doubts.length ? 'وتكلم بعض العلماء في ثبوته، وكلامهم تحت المواضع.' : 'وجوده في الكتب لا يعني وحده ثبوت سنده.', from: src(first[0]), points: [...list(first.slice(1)), ...doubts] };
    if (other && other[1] > 2) { const L = count(other[0]).sort((a, b) => YEAR(a) - YEAR(b)); return { ...base, level: 'sure', verdict: 'other', lead: `المعروف في الكتب أنه ${to(other[0])}، ولم نجد من نسبه إلى ${ask.who}${M.length ? ' إلا قليلًا' : ''}.`, from: src(L[0]), points: [...list(L.slice(1)), ...doubts] }; }
    return { ...base, level: 'near', verdict: 'unknown', lead: `ورد هذا القول في ${booksIn(n)}${wide}، ولم نجد في هذه المواضع من نسبه إلى ${ask.who} صراحة.`, from: src(old[0]), points: list([...far, ...old.slice(1)].filter((x, i, a) => a.indexOf(x) === i)) };
  }
  const sum = top.reduce((a, b) => a + b[1], 0), L = top.length ? count(top[0][0]).sort((a, b) => (b.by.told || 0) - (a.by.told || 0) || YEAR(a) - YEAR(b)) : [], rest = top.slice(1, 3).filter(x => x[1] >= Math.max(2, sum * .15));
  const sage = [...told].sort((a, b) => b[1] - a[1])[0]; if (ask.ask === 'who' && sage && sage[1] > 1) { const M = P.filter(x => x.by.told && x.by.name === sage[0]).sort((a, b) => YEAR(a) - YEAR(b)), holy = votes.get('النبي ﷺ') || 0; return { ...base, level: 'sure', verdict: 'who', name: sage[0], lead: `هو من كلام ${sage[0]}: نصّ على ذلك ${booksIn(sage[1]).replace(/^كتابين$/, 'كتابان')}${holy && sage[0] !== 'النبي ﷺ' ? '. وترويه كتب حديثًا عن النبي ﷺ' : ''}.`, from: src(M[0]), points: [...list(M.slice(1), 4), ...doubts] }; }
  if (ask.ask === 'who' && top.length && top[0][1] >= 2 && top[0][1] > sum * .5) return { ...base, level: 'sure', verdict: 'who', name: top[0][0], lead: `هو ${to(top[0][0])}: نسبه إليه ${booksIn(L.length).replace(/^كتابين$/, 'كتابان')}${rest.length ? `. ونسبته كتب أقل إلى ${rest.map(x => x[0].replace(/^أبو /, 'أبي ')).join('، وإلى ')}` : ''}.`, from: src(L[0]), points: list(L.slice(1)) };
  if (ask.ask === 'who' && top.length > 1 && top[0][1] >= 2) return { ...base, level: 'near', verdict: 'many', lead: `اختلفت الكتب في قائله: ${top.filter((x, i) => i < 2 || x[1] > 1).slice(0, 3).map(([k, v]) => `${k} (${ar(v)})`).join('، ')}.`, from: src(L[0]), points: list([...top.slice(1, 3).map(([k]) => count(k)[0]), ...old].filter((x, i, a) => x && x !== L[0] && a.indexOf(x) === i)) };
  return { ...base, level: ask.ask === 'where' ? 'sure' : 'near', verdict: 'places', ...(ask.ask === 'who' && alone.length && { note: `نسبه كتاب واحد إلى ${alone[0]}${alone[1] ? `، وآخر إلى ${alone[1]}` : ''}، ولا يكفي ذلك للجزم بقائله.` }), lead: `ورد في ${booksIn(n)}${wide}${ask.ask === 'who' ? '، ولم تُسمِّ هذه المواضع قائله' : ''}${old[0].died ? `. وأقدمها ${to(old[0].author)} المتوفى سنة ${ar(old[0].died)} هـ` : ''}.`, from: src(old[0]), points: list(old.slice(1)) };
}
