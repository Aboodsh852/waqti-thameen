import { discover, moreWitnesses, query as quoteQuery, voiceStore } from './echo.mjs';
// What can be looked up, counted or reckoned is never given to a model. These answers cost nothing, take a moment, and are not taken from the reader's
// questions of the day: the shares of an estate, the Quran, the hadiths, who said a saying, the meaning of a word.
import { key, stem, words } from './shelf.mjs';
import { clean, inside, library, placed, sentences, shared } from './study.mjs';
import { Mushaf, answer as aboutVerse, asks as asksVerse, at as verseAt, flat, neat, upto } from './quran.mjs';
import { Hadiths, cite as fromWeb, citeSunan, graded, points as webPoints, scholars } from './hadith.mjs';
import { inside as within, places, saying, tokens, verify, quoteLinks } from './sayings.mjs';
import { DICT, Lexicon, senses, shown, fit, skin } from './lexicon.mjs';
import { asked, divides, gather, money, share } from './heirs.mjs';
import { reckon } from './kin.mjs';
import { Men, who, whoAsked } from './people.mjs';

/** the small books of reference, opened once in the life of the worker */
export const desk = shared((env, store) => ({ M: new Mushaf(store), H: new Hadiths(store), U: new Hadiths(store, 'sun'), X: new Lexicon(store), P: new Men(store) }));
/** the numbers of the footnotes are no part of what is quoted */
const bare = t => (t || '').replace(/\s*[([]\s*¬[^)\]]{0,6}[)\]]/g, '').replace(/(?<=[»"”])\s*\([٠-٩\d]{1,3}\)/g, '');
export const source = (x, quote) => ({ b: x.b, p: x.p, title: clean(x.title), author: x.author, at: placed(x), of: 'book', chapter: x.head ? inside(x, quote) : '', quote: bare(quote), here: false });
const N = s => s.replace(/[\u064b-\u065f\u0670\u0640]/g, '').replace(/[أإآ]/g, 'ا').replace(/ى/g, 'ي').replace(/ؤ/g, 'و').replace(/ئ/g, 'ي').replace(/\s+/g, ' ').trim(), inner = q => (/[«"“{﴿]\s*([^»"”}﴾]{2,700})[»"”}﴾]/.exec(q) || [])[1] || '';
const ar = n => String(n).replace(/\d/g, d => '٠١٢٣٤٥٦٧٨٩'[d]);

// ---------------------------------------------------------------- the shares of an estate
export async function estate(env, g, sum, q = '') {
  const { M, H } = desk(env), { b: B } = library(env), a = asked(q, share(g, sum)); await M.open(); const V = { n11: verseAt(4, 11), n12: verseAt(4, 12), n176: verseAt(4, 176) }, points = [];
  if (a.proofs.includes('rest') || a.table.some(r => /تعصيب|الباقي/.test(r.why))) { const e = await H.find('ألحقوا الفرائض بأهلها فما بقي فهو لأولى رجل ذكر', { least: .7 }).catch(() => null); if (e) points.push({ text: 'الدليل على الباقي', kind: 'proof', cites: [fromWeb(e, e.x)] }); }
  return { ...a, level: g.firm === false ? 'near' : 'sure', free: true, heirs: [...g.h].map(([k, n]) => [k, n]), verse: a.proofs.filter(p => V[p]).map(p => M.verse(V[p])), points, from: null, note: [g.firm === false ? 'هكذا فهمنا الورثة من كلامك. راجعهم، وصحّح ما خالف الواقع.' : '', 'تُقسم التركة بعد قضاء الدين وتنفيذ الوصية من الثلث.'].filter(Boolean).join(' '), stats: { books: B.count || 0 } };
}

// ---------------------------------------------------------------- what the commentators of the hadiths say after they quote it
const SHARH = /شرح|فتح الباري|عمدة القاري|تحفة الأحوذي|عون المعبود|فيض القدير|جامع العلوم|سبل السلام|نيل الأوطار|دليل الفالحين|مرقاة|إكمال المعلم|المنتقى شرح|التمهيد|الاستذكار|المفهم|معالم السنن|إرشاد الساري|كشف المشكل|التيسير بشرح|ذخيرة العقبى|البحر المحيط الثجاج|منحة العلام|توضيح الأحكام/, OPENS = /^[\s»"”)\]،.:؛*\d٠-٩(¬-]*(?:رواه[^.]{0,80}\.|متفق عليه\.?|أخرجه[^.]{0,80}\.)?\s*(?:قوله|أي|معناه|معنى|يعني|فيه|في هذا|هذا الحديث|هذا الكلام|المراد|والمراد|قال|يريد|المعنى|والمعنى|بيان|الشرح|شرح|من فوائد|دل|يدل|وفيه|وهذا|أراد|اعلم|اشتمل|بين|يخبر)/;
/** the commentaries that readers know, by their worth to one who wants the meaning; the others are asked only where these are silent */
const KNOWN = new Map([[9260, 3], [949, 3], [21543, 2.6], [1711, 2.6], [1673, 2.6], [9945, 2.4], [13604, 2.2], [11325, 2.2], [140, 2], [132524, 2], [11244, 2], [9794, 2], [21660, 1.6], [21662, 1.5], [5760, 1.5], [1082, 1.5], [8176, 1.5], [23, 1.5], [4469, 1.5], [18568, 1.5], [122096, 1.4], [1665, 1.4], [7719, 1.3], [5756, 1.3], [122406, 1.3], [1442, 1.3], [1218, 1.3], [5906, 1.2], [21701, 1.2], [8862, 1.2]]);
/** the commentator's own words: what only tells the hadith again, or its chain, or who related it, is passed over */
const plainly = t => t.replace(/[\u064b-\u0652\u0670]/g, ''), TELLS = /^[\d٠-٩\s()[\]*.…-]*(و|ح و)?(حدثنا|حدثني|أخبرنا|أخبرني|أنبأنا|وعن|عن|رواه|رواهما|أخرجه|خرجه|متفق|هذا حديث|تقدم|قال (الحاكم|الترمذي|البيهقي|الدارقطني|أبو عيسى|ابن عبد البر))(?=[\s:،])/, SPEAKS = /^[\s[(]*(الشرح|\[الشرح|قال (الشيخ|المؤلف|العلماء|الحافظ|النووي|الخطابي|القاضي|المازري|أهل)|قوله|معناه|معنى|المعنى|ومعنى|المراد|والمراد|يعني|أي|هذا الحديث|وهذا الحديث|في هذا الحديث|في الحديث|وفي هذا الحديث|وفيه|فيه|دل)(?=[\s:،\])])/;
function beyond(t, self) {
  const own = new Set(tokens(self)), again = x => { const w = tokens(x); return !w.length || TELLS.test(plainly(x)) || w.filter(y => own.has(y)).length / w.length > .6; }, L = sentences(t, 3400);
  const chain = x => /(إسناد|مرسلا|مسندا|موصولا|من رواية|من طريق|ابن ماجه|الدارقطني|البيهقي|الحاكم)/.test(plainly(x)); let k = 0; while (k < L.length && (again(L[k]) || k < 9 && chain(L[k]))) k++; if (k >= L.length) k = 0; // the last words of the hadith may run into the first of the commentator
  if (L[k]) { const w = L[k].split(' '); let n = 0, miss = 0, cut = 0; for (; n < w.length && miss < 2; n++) { const y = tokens(w[n])[0]; if (!y) continue; if (own.has(y)) { miss = 0; cut = n + 1; } else miss++; } if (cut > 3 && w.length - cut > 5 && !SPEAKS.test(plainly(L[k]))) L[k] = w.slice(cut).join(' '); }
  const from = k || !SPEAKS.test(plainly(L[0] || '')) ? L.slice(k, k + 14).findIndex(x => SPEAKS.test(plainly(x)) && !again(x)) : 0; return L.slice(k + Math.max(0, from)).join(' ');
}
/** how much of the hadith's own matter the words after it speak of */
const matter = (self, quote) => { const W = [...new Set(tokens(self).filter(w => w.length > 2 && !/^(الله|رسول|النبي|صلي|عليه|وسلم|قال|الي|علي|الذي|التي|الا|انما|وانما|كان|كانت|هذا|ذلك|ومن|فمن|وفي|كل)$/.test(w)))].slice(0, 14).map(stem), Q = new Set(tokens(quote).map(stem)); return W.length ? W.filter(w => Q.has(w)).length / Math.min(W.length, 6) : 0; };
export async function commentary(B, text, { most = 4, size = 640, keep = null, self = text } = {}) {
  let L = keep ? [] : await within(B, text, [...KNOWN.keys()], { least: .82, most: 3 }).catch(() => []); if (!L.length) L = (await places(B, text, { most: 120, least: .8 })).filter(x => (keep ? keep(x) : x.s === 6 || SHARH.test(x.title)));
  const worth = x => (KNOWN.get(x.b) || 0) * .6 + (OPENS.test(x.whole.slice(x.z)) ? .8 : 0) + (x.whole.length - x.z > 160 ? .4 : 0) + x.score, first = L.sort((a, b) => worth(b) - worth(a)).slice(0, 18);
  const got = await Promise.all(first.map(async x => { const R = await B.raw(x.at, 5).catch(() => []), all = R.filter(r => Math.abs(r.p - x.p) < 4).map(r => r.text).join('\n'), i = all.indexOf(x.whole.slice(Math.max(x.a, x.z - 24), x.z)); if (i < 0) return null; const t = neat(all.slice(i + Math.min(24, x.z - x.a))).replace(/^[\s»"”)\]،.:؛*\d٠-٩-]+/, ''), quote = upto(beyond(t, self), size), of = matter(text, quote); return quote.length < 60 || of < .3 ? null : { ...x, quote, last: worth(x) + 3 * Math.min(1, of) + (SPEAKS.test(plainly(quote)) || matter(text, quote.slice(0, 200)) >= .3 ? 1.5 : 0) }; }));
  const seen = new Set(); return got.filter(Boolean).sort((a, b) => b.last - a.last).filter(x => !seen.has(x.b) && seen.add(x.b)).slice(0, most);
}

// ---------------------------------------------------------------- the meaning of a hadith
const HADITH = /(?:حديث|قول النبي|قول الرسول|قول رسول الله|قوله ﷺ|قوله صلى الله عليه وسلم|قوله عليه (?:الصلاة و)?السلام|قال النبي|قال رسول الله|قال الرسول|قال ﷺ)/, MEANING = /(?:^|\s)(?:ما\s)?(?:شرح|اشرح|معنى|معني|فوائد|فائدة|ما يستفاد|المستفاد|المقصود|المراد|تفسير|وضح|بيان)(?:\s|$)/;
function hadithAsked(q) { const t = q.replace(/[\u064b-\u065f\u0670\u0640]/g, ''); if (!HADITH.test(t) || !MEANING.test(t)) return '';
  // The example sentence can mention a hadith without asking for its explanation.
  if (/في (?:جملة|عبارة|سياق) /.test(t) && wordAsked(q)?.around) return '';
  const i = inner(q); if (i && tokens(i).length > 1) return i; const m = new RegExp(HADITH.source + '(?:\\s*(?:النبي|الرسول|رسول الله))?\\s*(?:ﷺ|صلى الله عليه وسلم|عليه (?:الصلاة و)?السلام)?\\s*(?:في الحديث)?\\s*:?\\s*(.{8,400}?)\\s*[؟?]*$').exec(t); return m && tokens(m[1]).length > 1 ? m[1].replace(/^(?:الذي قال فيه|الشريف|التالي|الآتي|هذا|أن|إن النبي قال)\s*:?\s*/, '').replace(/\s*(?:وما (?:صحته|درجته|فوائده|معناه)|وهل (?:هو )?(?:صحيح|يصح)).*$/, '') : ''; }
async function hadith(env, q, text) {
  const { H } = desk(env), { b: B } = library(env), e = await H.find(text, { least: .76 }), L = await commentary(B, e ? core(e.x, text) : text, { most: 4, self: e?.x || text }).catch(() => []); if (!e && (!L.length || tokens(text).length < 3)) return null; // two words are a hadith only where a hadith of these words is known
  const books = L.map(x => ({ text: '', kind: 'book', cites: [source(x, x.quote)] })), stats = { books: B.count, of: { books: B.count } }; if (e) return { kind: 'hadith', level: 'sure', free: true, lead: e.e, hadith: e.x, grade: graded(e), from: fromWeb(e, e.e), points: [...webPoints(e, { meaning: false }), ...books], stats };
  return { kind: 'hadith', level: 'sure', free: true, lead: books[0].cites[0].quote, hadith: text, grade: '', from: books[0].cites[0], points: books.slice(1), stats };
}
/** the books that lay the schools side by side */
const LAW = new Set([11430, 384, 9849, 6228, 21739, 30065]);
/** who may marry whom: reckoned from the family, with the verse, the hadith and, where the schools part, the words of the encyclopedia of law */
export async function kinship(env, v) {
  const { M, H } = desk(env), { b: B } = library(env); await Promise.all([M.open(), B.open()]); const both = v.ask === 'both', points = [];
  const OPEN5 = 'وإن قلّت الرضعات عن خمس ففيها قولان: تحرّم عند الحنفية والمالكية، ولا تحرّم عند الشافعية والحنابلة.', lead = v.split ? `في هذا قولان، لأن الرضعات أقل من خمس: ${both ? 'لا يجوز الجمع' : 'لا يحل الزواج'} عند الحنفية والمالكية، فقليل الرضاع عندهم ككثيره، ${both ? 'ويجوز' : 'ويحل'} عند الشافعية والحنابلة، فلا يحرّم عندهم أقل من خمس رضعات. ${v.why ? `والقرابة بينهما لو ثبت التحريم: ${both ? v.why : `هي ${v.why}`}.` : ''}`
    : both ? (v.ok ? `يجوز الجمع بينهما: ${v.why}.` : `لا يجوز الجمع بينهما في عصمة رجل واحد: ${v.why}.`) : v.ask === 'mahram' ? (v.ok ? `ليس محرمًا: ${v.why}.` : `نعم، هو محرم لها على التأبيد: هي ${v.why}.`)
    : v.forever ? `لا يحل هذا الزواج أبدًا: هي ${v.why}${v.near ? '، إن كان قد دخل بأمها' : ''}.` : !v.ok ? `لا يحل هذا الزواج الآن: ${v.why}.${v.wait ? ' فإن انتهى الزواج الأول بوفاة، أو بطلاق وانقضت العدة، زال هذا المانع.' : ''}` : `يحل هذا الزواج من جهة القرابة والرضاع${v.why ? `: ${v.why}` : ''}.${v.wait ? ' لكن بعد انقضاء عدة الأولى.' : ''}`;
  const has = p => v.proof.includes(p), verse = [has('father') && verseAt(4, 22), (has('kin') || has('together')) && verseAt(4, 23), has('rest') && verseAt(4, 24)].filter(Boolean).map(n => M.verse(n));
  const told = async (text, title) => { const e = await H.find(text, { least: .7 }).catch(() => null); if (e) points.push({ text: title, kind: 'proof', cites: [fromWeb(e, e.x)] }); }; if (v.milk || v.milky) await told('يحرم من الرضاع ما يحرم من النسب', 'الدليل من السنة'); if (has('together')) await told('لا يجمع بين المرأة وعمتها ولا بين المرأة وخالتها', 'الدليل من السنة');
  if (v.milk) { const f = await B.look([[['رضعات'], ['خمس'], ['قليل', 'كثير'], ['الحنفية', 'المالكية', 'مالك']]], () => 8, { only: LAW, one: true }).catch(() => new Map()), R = await B.read((f.get('all') || []).map(x => x[0])), plain_ = t => t.replace(/[\u064b-\u0652]/g, ''), x = R.find(x => /خمس رضعات/.test(plain_(x.text)) && /(الحنفي|ابو حنيفة|أبو حنيفة|أبي حنيفة)/.test(plain_(x.text)) && /(الشافعي|الحنابلة|أحمد)/.test(plain_(x.text))); if (x) points.push({ text: 'عدد الرضعات عند المذاهب', kind: 'school', cites: [source({ ...x, ...B.about(x.b) }, upto(neat(x.text), 620))] }); }
  return { kind: 'kin', level: 'sure', free: true, split: v.split, lead: lead.replace(/\s+/g, ' ').trim(), note: [v.milk && !v.split && v.unsaid ? OPEN5 : '', v.milk || v.milky ? 'هذا إن ثبت الرضاع في أول سنتين، ولم يكن بينهما رضاع آخر.' : 'هذا من جهة القرابة وحدها، إن كانت كما ذُكرت ولم يكن بينهما رضاع.'].filter(Boolean).join(' '), verse, points, from: null, stats: { books: B.count } };
}
/** the words of the Prophet himself, without the chain before them */
const core = (x, asked_) => { const m = /«([^»]{12,})»/.exec(x); return m && tokens(m[1]).length <= 40 ? m[1] : asked_; };

// ---------------------------------------------------------------- the meaning of a word
const WORD = /^(?:(?:ما|ماذا|وش|شو|ايش|اش)\s+)?(?:(?:هو|هي|ذا)\s+)?(?:معني|معنا|تعني|يعني|تعريف|المقصود ب|المراد ب|جمع|مفرد|مرادف|مرادفات|ضد|عكس|شرح|تفسير)\s+(?:(?:ال)?(?:كلمة|كلمه|لفظة|لفظه|لفظ|مفردة|مفرده|مصطلح)\s+)?(.+)$/;
export function wordAsked(q) {
  let t=N(q).replace(/[؟?!.]+$/, '').trim();
  const casual=/^(?:وش|شو|ايش|اش) /.test(t);
  t=t.replace(/^(?:شو|ايش|وش|اش|ما) (?:هو )?(?:المقصود|المراد) ب\s*/, 'معني ')
     .replace(/^(?:يعني ايه|شو معني|ايش معني|ايه معني|شو يعني|ايش يعني) /,'معني ');
  const m=WORD.exec(t);
  if(!m)return null;
  let rest=m[1].replace(/^[«"“\s]+/,''),around='';
  const prefix=t.slice(0,t.length-m[1].length);
  let told=/(?:كلم[ةه]|لفظ|مفرد[ةه]|جمع|مفرد|مرادف|مصطلح)/.test(prefix);
  const f=/^(.{2,40}?)[»"”]?\s+(?:في (?:اللغ[ةه]|المعجم|المعاجم|القاموس|لسان العرب)|لغ[ةه]|لغويا|عند العرب|في العربي[ةه])$/.exec(rest);
  if(f){told=true;rest=f[1]}
  const g=/^([ء-ي]+)[»"”]?\s+في (?:جمل[ةه]|عبار[ةه]|سياق|قول[ه]?|الاي[ةه]|الحديث|حديث|البيت|بيت|هذه|هذا|سور[ةه])\s*[:،]?\s*(.+)$/.exec(rest);
  if(g&&(told||/في (?:جمل[ةه]|عبار[ةه]|سياق)/.test(rest))){rest=g[1];around=g[2];told=true}
  rest=rest.replace(/[»"”،.:]+$/g,'').trim();
  const n=rest.split(' ').length;
  if(n>2||!/[ء-ي]{2,}/.test(rest))return null;
  if(n===1&&(casual||/^(?:ما )?معني /.test(t))&&!/^(ال)?(?:اي[ةه]|حديث|قران|رؤيا|حلم|حكم|سور[ةه])$/.test(rest))told=true;
  return {word:rest,told,around,n};
}
export async function word(env, q, w, decide) {
  const { X } = desk(env), { f: F, b: B } = library(env); await Promise.all([X.open(), F.open()]); const one = w.n === 1 ? w.word : w.word.split(' ').at(-1), show = original(q, w.word); const df = i => { const j = F.find(key('q:' + (words(i)[0] || i)), true); return j < 0 ? 0 : F.df[j]; };
  if (!w.told && (w.n > 1 || df(one) > 24)) return null; const kind = /قوله تعالى|الآية|سورة|القرآن/.test(q) ? 'quran' : /حديث/.test(q) ? 'hadith' : ''; let S = await senses(X, w.n > 1 ? show.replace(/ /g, '') : show, { around: w.around, kind, max: 7, expand: !!w.around, contextual:env.CONTEXT_RANK==='1' }); if (!S.length || S[0].score < 1.9) return null;
  // beside other words the sense is chosen by what is around it
  if (w.around && decide) { const L = await fit([{ word: one, at: 0, around: w.around.includes(one) ? w.around : one + ' ' + w.around, S }], decide).catch(() => []); if (L[0]) S = [S.find(s => shown(s.text) === L[0].text) || S[0], ...S.filter(s => shown(s.text) !== L[0].text)]; }
  const c = s => ({ b: s.b, p: s.p, title: DICT[s.b][0], author: DICT[s.b][1], at: placed({ vol: s.at?.split('/')[0], page: s.at?.split('/')[1] }), of: 'book', chapter: s.h ? s.h.slice(0, 60) : '', quote: shown(s.text, 420), here: false }), used = new Set([S[0].b]), more = []; for (const s of S.slice(1)) if (!used.has(s.b) || more.length < 2 || !w.around && s.score >= S[0].score-.75) { used.add(s.b); more.push(s); }
  const units = /(?:^| )(?:سنوات|اعوام|سنين|عاما|عامين|سنتين|سن[هة]|ايام|اشهر|شهور)(?: |$)/;
  const numberOnly = units.test(N(w.around||'')) && /من الاعداد/.test(N(S[0].text)) && !units.test(N(S[0].text));
  const close = more.some(s=>s.score>=S[0].score-.4 && skin(s.h.split(' ')[0])===skin(S[0].h.split(' ')[0]));
  const note = numberOnly ? 'هذا الشاهد يشرح العدد فقط، ولم أجد فيه تحديدًا للمدّة الزمنية.'
    : close && !w.around ? 'لهذه الكلمة أكثر من معنى. اكتبها في جملة لتحديد المقصود.'
    : close ? 'تقاربت معاني الكلمة في هذا السياق. راجع الشواهد الأخرى قبل اختيار المعنى.' : '';
  return { kind: 'words', level: note?'near':'sure', ...(note?{note}:{}), free: true, word: show, lead: shown(S[0].text, 420), from: c(S[0]), points: more.slice(0, 5).map(s => ({ text: '', kind: 'book', cites: [c(s)] })), stats: { books: B.count || 0 } };
}
const original = (q, w) => { const o = q.split(/[\s«»"“”؟?،:]+/), a = w.split(' '), i = o.findIndex((_, k) => a.every((z, j) => N(o[k + j] || '') === z)); return i < 0 ? w : o.slice(i, i + a.length).join(' '); };

// ---------------------------------------------------------------- the desk itself
/** the answer of a question that needs no model, or null. ask: the small model, used only to read the heirs of a story; decide: the decision model for one word */
export async function facts(env, q, { ask = null, decide = null } = {}) {
  const { b: B } = library(env), { M, H } = desk(env);
  if (divides(q)) { const g = await gather(q, ask); if (g?.h.size && !g.hard.length) return estate(env, g, money(q), q); if (g?.hard.length) return null; }
  const kin = await reckon(q, ask && ((S, t) => Promise.all([ask('quick', S, t, 300), ask('judge', S, t, 300)]))).catch(() => null); if (kin) return kinship(env, kin);
  await M.open(); const v = asksVerse(q, M); if (v) { await B.open(); const a = await aboutVerse(M, B, v); if (a) { if (v.ask === 'is' && !v.yes) { const s = await verify(B, { ask: 'grade', text: v.said, who: '' }, { cite: source }).catch(() => null), e = await H.find(v.said).catch(() => null); if (e) { a.lead += ` وهو ${graded(e)}`; a.points = [{ text: 'نص الحديث', kind: 'rest', cites: [fromWeb(e, e.x)] }]; } else if (s?.from || s?.points.length) { a.lead += s.verdict === 'sound' ? ` ${s.lead}` : ' وقد ورد في كتب أخرى، وهذه مواضعه.'; a.points = [...(s.from ? [{ text: '', kind: 'place', cites: [s.from] }] : []), ...s.points].slice(0, 5); } } return { ...a, free: true }; } }
  const theme=quoteQuery(q);
  if(theme){
    await B.open();
    const found=await discover(B,theme,{store:voiceStore(env,B)}).catch(()=>null);
    if(found)return found;
    return {kind:'saying',ask:'where',level:'absent',lead:'لم أجد موضعًا يجمع الكلمات المطلوبة. جرّب كلمة أخرى من العبارة أو اسم صاحبها.',free:true,points:[]};
  }
  const h = hadithAsked(q); if (h) { const a = await hadith(env, q, h); if (a) return a; }
  const s = saying(q); if (s) { const a = await said(env, s); if (a) return a; }
  const p = whoAsked(q); if (p) { await B.open(); const a = await who(desk(env).P, B, p); if (a) return a; }
  const w = wordAsked(q); if (w) { const a = await word(env, q, w, decide); if (a) return a; } return null;
}
/** did he say it, who said it, is it sound */
export async function said(env, s) {
  const { b: B } = library(env), { M, H } = desk(env); await Promise.all([B.open(), M.open()]); const v = s.text.split(/\s+/).length > 2 && M.find(s.text); if (v?.exact) { const a = await aboutVerse(M, B, { ask: 'is', yes: true, hit: v, said: s.text }); return { ...a, free: true, lead: a.lead.replace('نعم، هو من القرآن', 'هذا من كلام الله تعالى') }; }
  const { U } = desk(env), [a, e, u] = await Promise.all([verify(B, s, { cite: source, links:env.QUOTE_LINKS==='1' ? text=>quoteLinks(B.store,B.edition,text) : null, witnesses:(who,text)=>moreWitnesses(B,voiceStore(env,B),who,text) }), s.ask === 'grade' || s.ask === 'who' ? H.find(s.text).then(e=>s.ask==='who'&&!e?.exact?null:e).catch(() => null) : null, s.ask === 'grade' ? U.find(s.text, { least: .9 }).catch(() => null) : null]); a.free = true;
  // Many books ascribing a saying to the Prophet ﷺ prove only that it is on men's tongues. Whatever the reader asked, the men of hadith speak first.
  // A nearby mention is only a reason for caution. A grading of neighbouring
  // text must never turn an unresolved speaker into a positive attribution.
  if (s.ask==='who' && !e && a.checkGrade && a.verdict==='places') {
    return {...a,level:'near',name:'',lead:'لم تكفِ الشواهد لتحديد القائل. لا يُنسب الكلام إلى النبي ﷺ من السياق وحده دون التحقق من نص الحديث ودرجته.'};
  }
  const his = s.ask !== 'grade' && !e && (a.name === 'النبي ﷺ' || s.ask === 'said' && /النبي|رسول الله|الرسول|المصطفى/.test(s.who || '')), shared_ = s.ask === 'who' && !e && a.verdict === 'many' && /النبي ﷺ/.test(a.lead);
  if (his || shared_) {
    const g = await said(env, { ...s, ask: 'grade' }), firm = ['sound', 'good'].includes(g.verdict) && !g.split; if (shared_) return { ...a, note: `أما نسبته إلى النبي ﷺ: ${g.lead}`, points: [...(g.points || []).filter(p => p.kind === 'grade').slice(0, 2), ...a.points].slice(0, 6) };
    return { ...g, ask: s.ask, name: firm ? 'النبي ﷺ' : '', level: g.level === 'open' ? 'near' : g.level, lead: `${firm ? 'هو من كلام النبي ﷺ' : 'تنسبه كتب إلى النبي ﷺ، فلا تجزم به قبل معرفة درجته'}. ${g.lead}` };
  }
  // the men of hadith on the narration of the Sunan: beside the verdict on the words, or in its place where there is none
  if (u && !e) { const m = scholars(u), p = { text: 'من أحكام المحدثين', kind: 'grade', cites: [{ ...citeSunan(u), quote: m.lead }] }; if (a.verdict === 'sound' || a.by || a.level === 'sure' && a.verdict !== 'none' && m.verdict !== 'split') a.points = [p, ...a.points].slice(0, 7); else return { ...a, level: 'sure', verdict: m.verdict, split: m.split, lead: m.lead, from: citeSunan(u), points: [...(a.from ? [{ text: '', kind: 'place', cites: [a.from] }] : []), ...a.points].slice(0, 6) }; }
  if(!e&&s.ask!=='grade'&&(a.level==='absent'||a.level==='near'&&!a.saying&&!a.note)){
    const nearby=await discover(B,s,{store:voiceStore(env,B)}).catch(()=>null);
    if(nearby)return nearby;
  }
  if (!e) return a;
  const own = [{ text: 'نص الحديث', kind: 'rest', cites: [fromWeb(e, e.x)] }, { text: 'معنى الحديث', kind: 'rest', cites: [fromWeb(e, e.e)] }]; if (s.ask === 'grade') return { ...a, level: 'sure', verdict: 'sound', lead: graded(e), points: [...own, ...(a.from ? [{ text: '', kind: 'place', cites: [a.from] }] : []), ...a.points].slice(0, 7), from: fromWeb(e, e.x) }; if (a.verdict !== 'who' || a.name === 'النبي ﷺ') return { ...a, level: 'sure', verdict: 'who', name: 'النبي ﷺ', lead: `هو من كلام النبي ﷺ: ${graded(e)}`, from: fromWeb(e, e.x), points: [own[1], ...(a.from ? [{ text: '', kind: 'place', cites: [a.from] }] : []), ...a.points].slice(0, 6) }; return a;
}
