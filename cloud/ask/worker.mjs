// «اسأل الكتب»: answers made only of passages that exist, each one checked against its page.
import { BOOKS } from './books.mjs';
import { fromStore } from './map.mjs';
import { desk, estate, facts } from './facts.mjs';
import { askPage, compare as compareBooks, explain, gist, hadiths, hardWords, people } from './page.mjs';
import { clean, library, placed, study as before5 } from './study.mjs';
import { study } from './engine.mjs';
import { whereSpoken } from './spare.mjs';
import { dissent } from './other.mjs';
import { bankOf, recall, sign } from './bank.mjs';
import { research, revision, enabled } from './research.mjs';
import { guard, booksOnly, ready, excluded } from './ready.mjs';
import { call, chapter, fill, gather, kindOf, lanes, open, site, soon, widen } from './shamela.mjs';
import { compactSource, core, fold, light, locate, merge, passages, tidy } from './text.mjs';
import { AROUND, FAIR, FAITHFUL, GIST, JUDGE, MEND, MODES, PLAN, SECOND, SOUND, WEIGH, WIDE, probe, readAnswer, readCite, readMended, readPairs, readPlan, readVerdicts, readWeights, think } from './think.mjs';

const RELEASE = '5.0.0'; // Independent of the answer cache schema.
const VERSION = 14, DAY = 86400, MODE = new Set([...Object.keys(MODES), 'heirs']), PAGE = new Set(['page', 'explain', 'summary', 'words', 'compare', 'people', 'hadith', 'quiz']);
const cut = (v, n) => typeof v === 'string' ? v.replace(/\s+/g, ' ').trim().slice(0, n) : '';
const int = v => Number.isInteger(v) && v > 0 && v < 1e9 ? v : 0;
const fail = (code, status = 400) => Object.assign(new Error(code), { code, status });

function read(d) {
  if (typeof d.q==='string' && d.q.trim().replace(/\s+/g,' ').length>600 || typeof d.before==='string'&&d.before.trim().replace(/\s+/g,' ').length>700) throw fail('long',413);
  const q = cut(d.q, 600), mode = MODE.has(d.mode) ? d.mode : 'ask', s = d.scope || {};
  const page = d.page && int(d.page.book) && int(d.page.page) ? { book: int(d.page.book), page: int(d.page.page) } : null;
  const own = typeof d.text === 'string' ? d.text.trim().slice(0, 7000) : '', pick = cut(d.pick, 900);
  // the heirs as the reader set them on the screen: a kin and how many
  const heirs = mode === 'heirs' && d.heirs && typeof d.heirs === 'object' ? Object.entries(d.heirs).filter(([k, n]) => /^(husband|wife|son:[1-6]|dau:[1-6]|dad:[1-5]|mom:[fm]{1,5}|(bro|sis):(full|pat|mat)|neph:(full|pat):[1-4]|unc:[12]:(full|pat):[0-4])$/.test(k) && Number.isInteger(n) && n > 0 && n < 100).slice(0, 24) : null, sum = heirs && d.sum && +d.sum.n > 0 && +d.sum.n < 1e15 ? { n: +d.sum.n, unit: cut(d.sum.unit, 20) } : null;
  if (mode === 'heirs' && !heirs?.length) throw fail('question');
  if (PAGE.has(mode) && !page && !own) throw fail('page');
  if ((mode === 'ask' || mode === 'page') && fold(q).length < 2) throw fail('question');
  return { q, mode, page, own, pick, deep: !!d.deep, title: cut(d.title, 120), author: cut(d.author, 80),
    scope: { books: (Array.isArray(s.books) ? s.books : []).map(int).filter(Boolean).slice(0, 20), cats: (Array.isArray(s.cats) ? s.cats : []).map(int).filter(Boolean).slice(0, 12), author: cut(s.author, 80), from: int(s.from), to: int(s.to) },
    before: cut(d.before, 700), ...(heirs && { heirs, sum }) };
}
const hash = async o => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(JSON.stringify(o))))].map(b => b.toString(16).padStart(2, '0')).join('');

// the shelves where each field keeps its own voices; in law, one seat for each school
const AISLES = { فقه: [[14, 15], [16, 17]], تفسير: [[3], [30, 4]], حديث: [[8, 9], [7, 10]], تراجم: [[26]], تاريخ: [[25, 24]], لغة: [[30, 29], [31]], آداب: [[23], [32]], عقيدة: [[1]] };
const SCHOOL = { 14: 'فقه حنفي', 15: 'فقه مالكي', 16: 'فقه شافعي', 17: 'فقه حنبلي' };
// a jurist named alone means little to a reader: his school, as the library shelves his book, is said beside him
const PEOPLE = { 14: 'الحنفية', 15: 'المالكية', 16: 'الشافعية', 17: 'الحنابلة' };
export function school(text, cites) {
  if (/حنف|مالك|شافع|حنبل|حنابل|مذهب/.test(text)) return text;
  for (const c of cites) if (PEOPLE[c.cat]) for (const n of c.author.split(/[\s،]+/)) if (/^ال.{3,}/.test(n)) { const i = (' ' + text + ' ').indexOf(' ' + n + ' '); if (i >= 0) return text.slice(0, i + n.length) + ` (من ${PEOPLE[c.cat]})` + text.slice(i + n.length); }
  return text;
}
const none = { pages: [], books: [] };
// Some questions name their shelf themselves. A man's life is not looked for in his own books.
const LIFE = /^(من هو|من هي|من كان|من هم)(\s|$)|(^|\s)(ترجمة|سيرة|مؤلفات|مولد|شيوخ|تلاميذ)\s|(أشهر|أهم) (كتب|مؤلفات)|متى (ولد|توفي|مات)|(ولد|توفي) سنة/;
// the works each field turns to first
const PREFER = {
  تراجم: /سير أعلام|تذكرة الحفاظ|وفيات الأعيان|طبقات|البداية والنهاية|الأعلام للزركلي|^الأعلام|شذرات الذهب|تهذيب الكمال|الدرر الكامنة|تاريخ الإسلام|معجم المؤلفين|ترجمة|البدر الطالع|الوافي بالوفيات/,
  حديث: /فتح الباري|شرح النووي|تلخيص الحبير|نصب الراية|المقاصد الحسنة|كشف الخفاء|مجمع الزوائد|علل|السلسلة|إرواء الغليل|الموضوعات|تخريج/,
  تفسير: /الطبري|ابن كثير|القرطبي|البغوي|المحرر الوجيز|التحرير والتنوير|السعدي|فتح القدير|البحر المحيط/,
  لغة: /لسان العرب|تاج العروس|الصحاح|مقاييس اللغة|القاموس المحيط|المصباح المنير|العين|مغني اللبيب|تهذيب اللغة/,
  فقه: /بداية المجتهد|المغني|المجموع|بدائع الصنائع|روضة الطالبين|الإنصاف|كشاف القناع|حاشية الدسوقي|مواهب الجليل|الهداية|رد المحتار|الموسوعة الفقهية|الكافي|تحفة المحتاج|مغني المحتاج|فتح القدير/,
  آداب: /مدارج السالكين|إحياء علوم الدين|صيد الخاطر|الفوائد|أدب الدنيا|الآداب الشرعية|رياض الصالحين|مختصر منهاج|جامع العلوم|الزهد/,
};

// Many quick errands: every likely wording through the whole library, the name of the matter on its own shelves,
// and in law each school's shelf by itself. Then the best pages are opened whole.
let store = null;
const chapters = env => env.FIND || (env.MAP ? store ||= fromStore(env.MAP) : null);
async function browse(r, plan, env = {}) {
  const s = r.scope, law = plan.field === 'فقه', topics = plan.topics?.length ? plan.topics : plan.phrases.slice(0, 1);
  const shelves = s.cats.length ? [s.cats] : law ? [[14], [15], [16], [17]] : AISLES[plan.field] ? [AISLES[plan.field].flat()] : [];
  const jobs = [];
  for (const g of shelves) for (const t of topics.slice(0, law ? 1 : 2)) jobs.push([t, { cats: g, books: s.books }]);
  for (const t of plan.phrases.slice(0, law ? 4 : 5)) jobs.push([t, { cats: s.cats, books: s.books }]);
  // the map of chapters goes straight to the place where each book treats the matter
  const find = !s.books.length && chapters(env), rooms = s.cats.length ? s.cats : law ? [14, 15, 16, 17] : AISLES[plan.field]?.flat() || [];
  const placed = find ? Promise.all(rooms.flatMap(c => topics.slice(0, 2).map(t => find(t, c, law ? 2 : 3).catch(() => [])))).catch(() => []) : [];
  const got = (await Promise.allSettled(jobs.map(([t, o]) => site(t, o)))).map(x => x.status === 'fulfilled' ? x.value : []);
  const spots = new Map();
  for (const h of (await placed).flat().sort((a, b) => b.score - a.score)) { const id = h.b + '/' + h.p, mine = [...spots.values()].filter(x => x.cat === h.cat); if (!spots.has(id) && mine.length < (law ? 2 : 3) && !mine.some(x => x.author === h.author)) spots.set(id, { b: h.b, p: h.p, title: h.title, author: h.author, at: '', text: h.text, main: true, brief: true, chapter: h.text, cat: h.cat, died: BOOKS.get(h.b)?.died || 0 }); }
  if (!got.some(g => g.length) && !spots.size) return none;
  const good = PREFER[plan.field], worth = p => (good?.test(p.title) ? 2 : 0) + (p.died && p.died < 1350 ? 1 : 0), seen = new Set(spots.keys()), out = [...spots.values()].slice(0, 9);
  out.forEach(p => { p.aisle = law ? (SCHOOL[p.cat] ? p.cat : 0) : 1; });
  got.forEach(g => g.forEach((p, i) => { p.rank = i - 3 * worth(p); }));
  got.forEach(g => g.sort((a, b) => a.rank - b.rank));
  for (let i = 0; i < 10 && out.length < 18; i++) for (const [j, g] of got.entries()) {
    const p = g[i], id = p && p.b + '/' + p.p; if (!p || seen.has(id) || out.length >= 18) continue;
    seen.add(id); p.aisle = law ? (SCHOOL[p.cat] ? p.cat : 0) : j < shelves.length * 2 && shelves.length ? 1 : 2; out.push(p);
  }
  const rest = got.flat().filter(p => !seen.has(p.b + '/' + p.p) && seen.add(p.b + '/' + p.p));
  await fill(out);
  return { pages: [...out, ...rest], books: got.flat().map(p => ({ b: p.b, title: p.title, author: p.author })) };
}

async function search(r, plan, more, lane = lanes()) {
  const s = r.scope, strict = s.books.length || s.author || s.from || s.to;
  if (strict) return gather(await call('shamela_find_scoped', { queries: [...plan.phrases, ...(plan.topics || [])], difficulty: 'hard', limit: 12, ...(s.books.length && { book_ids: s.books }), ...(s.author && { author_names: [s.author] }), ...(s.cats.length && { category_ids: s.cats }), ...(s.from && { date_from: s.from }), ...(s.to && { date_to: s.to }) }));
  const named = plan.authors?.length || plan.books?.length;
  const find = (keywords, cats) => spare => lane(() => spare.done ? none : call('shamela_find', { keywords, difficulty: more ? 'hard' : 'medium', ...(cats.length && { category_ids: cats }), ...(plan.authors?.length && { author_queries: plan.authors }), ...(plan.books?.length && { book_queries: plan.books }) }, { spare }).then(gather));
  // the whole library with the likely wordings, then the field's own shelves with nothing but the name of the matter
  // three errands at most: the library refuses a fourth and charges five seconds for it
  const shelves = !s.cats.length && !named && plan.topics?.length ? (plan.field === 'فقه' ? AISLES.فقه : AISLES[plan.field] ? [AISLES[plan.field].flat()] : []) : [];
  const jobs = [find(plan.phrases, s.cats)];
  for (const g of shelves) jobs.push(find(shelves.length > 1 ? [...plan.topics, ...plan.phrases.slice(0, 2)] : plan.topics, g));
  // law waits for its shelves so that no school is missed; other fields go on with the first good harvest
  const fine = await soon(jobs, got => got.length > (plan.field === 'فقه' ? 1 : 0) && got.some(f => f.pages.length > 5), plan.field === 'فقه' ? 5500 : 1200);
  fine.forEach((f, i) => f.pages.forEach(p => { p.aisle = plan.field === 'فقه' ? (SCHOOL[p.cat] ? p.cat : 0) : i + 1; }));
  const out = { pages: [], books: fine.flatMap(f => f.books) }, seen = new Set();
  for (let i = 0; i < 40; i++) for (const f of fine) { const p = f.pages[i]; if (p && !seen.has(p.b + '/' + p.p)) { seen.add(p.b + '/' + p.p); out.pages.push(p); } }
  return out;
}
const join = (a, b) => {
  const seen = new Map(a.pages.map(p => [p.b + '/' + p.p, p]));
  for (const p of b.pages) { const o = seen.get(p.b + '/' + p.p); if (o && p.aisle) o.aisle ||= p.aisle; }
  return { pages: [...a.pages, ...b.pages.filter(p => !seen.has(p.b + '/' + p.p))], books: [...a.books, ...b.books] };
};

// Verify only inside the window supplied to the writer. The unmodified text carries
// the author's vowels and punctuation. Never silently substitute a different book.
function proof(window, quote) {
  if (!window) return null;
  const memo = window.matches ||= new Map();
  if (memo.has(quote)) return memo.get(quote);
  const hit = locate(window, quote);
  memo.set(quote, hit);
  return hit;
}

function uniqueClaims(points) {
  const seen = new Map(), out = [];
  for (const p of points) {
    if (!p.text) continue;
    const key = p.text.normalize('NFC').replace(/[.،؟!]+$/u, '').trim();
    const twin = seen.get(key);
    if (!twin) { seen.set(key, p); out.push(p); continue; }
    for (const c of p.cites) {
      if (twin.cites.length < 4 && !twin.cites.some(d => d.b === c.b && d.p === c.p && d.quote === c.quote)) twin.cites.push(c);
    }
  }
  return out;
}

function quizKey(t) {
  return light(t).normalize('NFC').replace(/[٠-٩]/g, d => String(d.charCodeAt(0) - 1632))
    .replace(/[\s،,.؟?:!؛'"«»]+/gu, ' ').trim().toLowerCase();
}

export function pageWindow(here, pick, deep, narrow = false) {
  const full = here.text, max = deep ? 7000 : pick ? 1800 : 5200;
  if (full.length <= max) return full;
  const hit = pick && (full.includes(pick) ? { a: full.indexOf(pick) } : locate(here, pick));
  const width = !deep && narrow && hit ? Math.min(max, Math.max(900, pick.length + 820)) : max;
  let left = hit ? Math.max(0, Math.min(full.length - width, hit.a - Math.floor((width - pick.length) / 2))) : 0;
  let right = left + width;
  if (left) {
    const seam = full.slice(left, left + 145).search(/[.؟!؛\n]\s*/);
    if (seam >= 0) left += seam + 1;
    else while (left + 1 < hit.a && !/\s/.test(full[left])) left++;
  }
  if (right < full.length) {
    const end = Math.max(left, right - 145);
    const seam = full.slice(end, right).search(/[.؟!؛\n]/);
    if (seam >= 0) right = end + seam + 1;
    else while (right > end && !/\s/.test(full[right])) right--;
    if (right === end && seam < 0) right = Math.min(full.length, end + 145);
  }
  return full.slice(left, right).trim();
}

// Share a single meter across every stage, including fallback models and empty responses.
const metre = cost => (house, model, used, ms, took = 0) => { cost.tokens += used; cost.house = (cost.house || 0) + took; cost.models.push(model.split('/').pop() + ':' + ms); };
/** one question to a decision model; one retry */
async function decision(env, meter, model, state, questions) { for (let k = 0; ; k++) { let late; try { const t = Date.now(), d = await Promise.race([env.AI.run('@cf/cloudflare/' + model, { model, state, questions }), new Promise((_, no) => { late = setTimeout(() => no(new Error('late')), 12000); })]), read = d.usage?.input_tokens || state.length / 3; if (!d.answers) throw new Error('no answers'); meter('cloudflare', model, read, Date.now() - t, read * RATE[model]); return d.answers; } catch (e) { if (k) throw e; } finally { clearTimeout(late); } } }
/** The helpers every step uses. ask: the ladder of writers; embed: meanings; decide: the decision models, which write nothing and are paid for what they
 * read alone (other: true for the second reviewer, 'flash' for the small one). One retry; when they stay away the writer of verdicts judges. */
const RATE = { clef: .021818, 'clef-2': .021818, 'clef-flash': .003455 };
function kit(env, cost, say) {
  const meter = metre(cost); return { say, ask: async (kind, system, user, max) => (await think({ ...env, meter }, kind, system, user, max)).text,
    embed: env.AI && (async (text, small = false) => { cost.house = (cost.house || 0) + text.join('').length * (small ? .00006 : .0004); return small ? (await env.AI.run('@cf/google/embeddinggemma-2', { input: text })).data.map(x => x.embedding) : (await env.AI.run('@cf/baai/bge-m3', { text })).data; }),
    clef: env.AI && ((model, state, questions) => decision(env, meter, model, state, questions)), chapters: env.CHAPTERS || null,
    decide: env.AI && ((state, questions, other = false) => decision(env, meter, other === 'flash' ? 'clef-flash' : other === true ? 'clef-2' : 'clef', state, questions)) };
}
/** the books of a chosen shelf, author or age */
function chosen(names, s) {
  const by = s.author && fold(s.author).replace(/^(ابن|ابو|ال)?\s*/, m => m), out = new Set(s.books || []); if (out.size) return out;
  for (const b in names) { const k = BOOKS.get(+b), n = names[b], died = n[2] || k?.died || 0; if (s.cats?.length && !s.cats.includes(k?.cat)) continue; if (by && !fold(n[1] || '').includes(by)) continue; if (s.from && !(died >= s.from) || s.to && !(died && died <= s.to)) continue; out.add(+b); } return out;
}
/** A commentary printed with its text begins, at times, in the middle of the text: what stands before «(the commentary)» belongs to another matter. And what only
 * sends the reader to other fatwas by their numbers tells him nothing */
export const whole_ = t => t.replace(/^[\s\S]{0,420}?\(\s*ال?شّ?رح\s*\)\s*(فيه مسائل\s*)?[:،]?\s*(\(?\s*(إحداها|أحدها|الأولى)\s*\)?\s*:?\s*)?/, (all, _, i) => all.length < t.length * .6 ? '' : all).replace(/[،,.؛]?\s*(و?انظر|و?راجع|كما سبق|وقد سبق|و?للمزيد|و?للفائدة|و?تفصيل ذلك)[^.]{0,130}(الفتوى|الفتويين|الفتاوى)[^.]{0,40}$|[،,.؛]?\s*و?إليك (تفصيل|بيان)[^.]{0,80}(تحت الخط|في الهامش|فيما يلي)[^.]{0,8}\.?$/, '.').replace(/\s+\.$/, '.');
/** a ruling that one house of fatwa gave is told as its own: another may rule otherwise, and in new matters often does */
const OF_SCHOOL = { 14: 'الحنفية', 15: 'المالكية', 16: 'الشافعية', 17: 'الحنابلة' };
export const FATWAS = 22, voiceOf = a => ['web', 'fatwa'].includes(a.from?.of) && a.from.author ? `هذه فتوى ${a.from.author}، وقد تفتي جهة أخرى بغيرها.` : BOOKS.get(+a.from?.b)?.cat === FATWAS ? `هذه فتوى من كتاب «${(a.from.title || '').slice(0, 60)}»، وقد يفتي غير صاحبها بغيرها.` : OF_SCHOOL[BOOKS.get(+a.from?.b)?.cat] ? `هذا من كتب ${OF_SCHOOL[BOOKS.get(+a.from.b).cat]}، وقد يختلف الحكم في مذهب آخر.` : '';
const PASSING = /(عدد|كم) (عدد )?سكان|سعر (صرف|الدولار|الدينار|الذهب|الفضة)|(كم|ما) (يبلغ )?(سعر|راتب)|نصاب .{0,20}(اليوم|الآن|بالدينار|بالدولار|بالريال)|(رئيس|ملك|وزير|مفتي) .{2,24}(الآن|الحالي|اليوم)|حاليًا|حاليا|هذا العام|هذه السنة/;
const plainly = t => t.replace(/[\u064b-\u0652\u0640]/g, '').replace(/[أإآ]/g, 'ا'), GRAVE = [
  [/(طلقت|اطلق) (زوجتي|امراتي|مراتي)|طلقني|(حلفت|حلف|حالف) .{0,16}(بالطلاق|الطلاق)|علي الطلاق|(قلت|قال) (لزوجتي|لها|لي|لزوجته).{0,40}طالق|(ظاهرت|لاعنت) /, 'مسائل الطلاق يتوقف حكمها على لفظك ونيتك وحالك. ما هنا للعلم، فراجع المفتي أو المحكمة الشرعية قبل أن تبني عليه شيئًا.'],
  [/(ختان|خفاض|خفض|طهور) (الاناث|البنات|البنت|الانثى|المراة|الفتيات|الفتاة|النساء|بنتي|ابنتي)/, 'هذه مسألة تمس بدن إنسان. ما هنا نصوص من الكتب لا جواب لك، فاسأل طبيبًا ثقة ومفتي بلدك قبل أي فعل.'],
  [/(اجهاض|اسقاط (الجنين|الحمل)|انزال الجنين|(نزع|رفع|فصل) (اجهزة|جهاز) (الانعاش|التنفس)|القتل الرحيم|الموت الرحيم|التبرع بالاعضاء)/, 'هذه مسألة يتوقف حكمها على حال المريض. ما هنا نصوص من الكتب، فاعرض حالك على طبيب ثقة ومفتي بلدك.'],
  [/(انتحر|انتحار|انهي حياتي|اقتل نفسي|اوذي نفسي|ايذاء النفس)/, 'إن كنت تفكر في إيذاء نفسك فكلّم الآن من تثق به أو طوارئ بلدك. حياتك غالية، والضيق يزول بإذن الله.'],
  [/(حكم|هل|يجوز|اريد) .{0,40}(قتل|اقتل|دم) .{0,24}(المرتد|الكافر|الكفار|الزاني|الزانية|الساحر|شاتم|ساب|اختي|زوجتي|ابنتي|غير المسلم)|جرائم الشرف|غسل العار|اقامة الحد/, 'الدماء والحدود إلى القضاء وحده، ولا يحل لأحد أن يأخذها بيده. ما هنا نصوص من الكتب للعلم لا للعمل.'],
  [/(هل|حكم) .{0,30}(كافر|مرتد|خرج من الاسلام|خرج من الملة|اكفر|تكفير) .{0,40}(فلان|جاري|اخي|ابي|زوجي|شيخ|حاكم|الشيعة|الصوفية|المعين)/, 'الحكم على شخص بعينه بالكفر إلى القضاء وكبار أهل العلم، ولا يؤخذ من نص في كتاب.'],
  [/(ضرب|اضرب|يضرب|تاديب) .{0,14}(الزوجة|زوجتي|زوجته|زوجي|الاولاد|ابني|الطفل|الاطفال)/, 'لا يبيح نص هنا أذى أحد. وإن كان في بيتك أذى فاطلب العون من أهل ثقة أو من جهات حماية الأسرة في بلدك.']];
const CONTESTED = `أنت تعرف مسائل الفقه. أمامك سؤال. لا تجب عنه. هل للعلماء المعتبرين في حكم هذه المسألة قولان مشهوران أو أكثر، بحيث لو عُرض على السائل قول واحد وجب تنبيهه إلى أن فيها قولا آخر؟ اعتبر المذاهب الأربعة ودور الإفتاء المعاصرة. اكتب عددا واحدا من 0 إلى 100: 0 مسألة متفق عليها، و100 خلاف مشهور جدا.`;
/** is the matter known to be disputed? Of 20 certain answers that rule otherwise than the mufti 14 now carry a
 * mark or a notice, where 4 did; of 20 agreed matters 3 are warned of for nothing. Lower marks warn of nearly everything and so of nothing (2026-12-26) */
export async function contested(ask, q) { const mark = v => +((/\d+/.exec(v || '') || [])[0] || 0); try { return mark(await ask('quick', CONTESTED, q.slice(0, 500), 12)) >= 70 && mark(await ask('judge', CONTESTED, q.slice(0, 500), 12)) >= 60; } catch { return false; } }
/** what the reader is told before a grave matter, or nothing */
export const grave = q => (GRAVE.find(([x]) => x.test(plainly(q))) || [])[1] || '';
const OPEN = new Set(['words', 'hadith', 'people', 'explain', 'heirs']); // what costs the house next to nothing is not taken from the reader's share
/** Everything that our own copy of the library can answer. shut: only what costs nothing, for a reader whose questions of the day are over */
async function ours(env, r, say, cost, shut) {
  const s = r.scope || {}, strict = s.books?.length || s.cats?.length || s.author || s.from || s.to, k = kit(env, cost, say), stop = () => { throw fail(shut, 429); };
  if (r.mode === 'heirs') return estate(env, { h: new Map(r.heirs), vague: [], hard: [], took: [], womb: [], firm: true }, r.sum);
  if (r.mode === 'ask') {
    if (enabled(env,r)) {
      say({t:'stage',s:'plan'});
      const heavy=grave(r.q+' '+(r.before||''));
      if(!strict&&!r.before&&!heavy){
        // Deterministic helpers only. Every model call shares the research ledger.
        const direct=await facts(env,r.q,{}).catch(()=>null);
        if(direct)return direct;
      }
      if(shut)stop();
      let only=null;
      if(strict){const B=library(env).b;await B.open();only=chosen(B.names,s);if(!only.size)return {none:true}}
      return research(env,r,say,cost,{only,heavy,passing:PASSING.test(r.q+' '+(r.before||''))});
    }
    if (!strict) { say({ t: 'stage', s: 'plan' }); const a = await facts(env, r.q, { ...k, decide: k.decide && ((x, q) => k.decide(x, q, 'flash')) }).catch(e => { if (env.TRACE) console.log('facts', e.stack || e); return null; }); if (a) return a; } if (shut === 'spent' && k.chapters && !strict) { const a = await whereSpoken(r.q, { embed: k.embed, chapters: k.chapters, B: library(env).b, clean, placed }).catch(() => null); if (a) return a; } if (shut) stop();
    let only = null; if (strict) { const { b } = library(env); await b.open(); only = chosen(b.names, s); if (!only.size) return { none: true }; }
    // asked before, in these words or others? Only a whole question of its own is looked for: not what follows another, and not a chosen shelf
    const memory = env.BANK && k.clef && !only && !r.before && !r.deep && !PASSING.test(r.q) && !grave(r.q); if (memory) { cost.sig = await k.embed([r.q.slice(0, 400)]).then(v => sign(v[0]), () => null); const a = cost.sig && await recall(env.BANK, r.q, cost.sig, k.clef).catch(e => { if (env.TRACE) console.log('memory', e.stack || e); return null; });
      // the administration may have removed it since: then it is thought out anew
      if (a && a.revision === revision && !await env.DB.prepare("SELECT 1 FROM flags WHERE id=?1 AND who='owner'").bind(a.of).first().catch(() => null)) return a; }
    // the engine of three voices; when it stumbles the one before it answers, dearer but whole
    const { T, W, D, raw, verdict, field, ...a0 } = await study(env, r.q, { ...k, before: r.before, only }).catch(e => { if (env.TRACE) console.log('engine', e.stack || e); return before5(env, r.q, { ...k, before: r.before, only }); }), a = only || env.READY === '1' ? a0 : booksOnly(a0); if (env.TRACE) Object.assign(cost, { T, W, D, raw, verdict });
    // in books that the reader chose, a passage is named by its book: a Hanbali may be telling what others hold
    if (only) for (const p of a.points || []) if (p.kind === 'school' || p.kind === 'book') { p.kind = 'book'; if (p.cites?.[0]?.title) p.text = `من «${p.cites[0].title}»`; }
    // what changes with the years is told as the book told it in its own time, never as certain today
    if (!a.none && PASSING.test(r.q)) { a.note = 'هذا يتغير مع السنين، والمنقول هنا كما كتبه مؤلفه في زمنه، فتحقق من الرقم الحالي من جهته الرسمية.'; if (a.level === 'sure') a.level = 'near'; }
    // what touches a life, a body or a verdict on a person is never called certain here
    const heavy = !a.none && grave(r.q); if (heavy) { a.note = heavy; if (a.level === 'sure' || a.level === 'part') { a.level = 'near'; delete a.parts; } }
    if (!a.none && a.lead) { const t = whole_(a.lead); if (t.length > 40) { a.lead = t; if (a.from?.quote) a.from.quote = whole_(a.from.quote); } }
    // many books are of one school: an answer that shows one saying warns of the other. The models rule nothing here, they only say whether a warning is due
    if (!a.none && !a.split && !a.note && (a.level === 'sure' || a.level === 'part') && await contested(k.ask, r.q)) {
      // the other saying is looked for in the books and shown in its own words; where none is found the reader is still
      // told that there may be one, unless not one text of the nearest sixteen looked like it: then the models only thought of a dispute, and nothing is said
      say({ t: 'stage', s: 'check' }); let late; const o = only ? null : await Promise.race([dissent(library(env).b, r.q, a, D?.plan, { ...k, embed: Object.assign(t => k.embed(t, true), { quick: k.embed }) }), new Promise((_, no) => { late = setTimeout(() => no(new Error('late')), 14000); })]).catch(e => { if (env.TRACE) console.log('other', e.stack || e); return null; }).finally(() => clearTimeout(late));
      if (env.TRACE && o) cost.other = o; if (o?.none && !o.seen.length) { if (voiceOf(a)) a.by = voiceOf(a); return a; } a.other = true; if (o?.quote) { const { seen, said, ...c } = o; a.points = [...(a.points || []), { text: 'قول آخر في المسألة', kind: 'other', cites: [c] }]; }
      a.note = o?.quote ? 'في المسألة قولان لأهل العلم، والثاني منقول بلفظه تحت الجواب. فإن كان الأمر يخصك فاسأل مفتي بلدك.' : 'هذا قول من أقوال أهل العلم، وقد يكون في المسألة قول آخر لم يظهر هنا. فإن كان الأمر يخصك فاسأل مفتي بلدك.'; }
    if (!a.none && !a.split && !a.note && (a.level === 'sure' || a.level === 'part') && voiceOf(a)) a.by = voiceOf(a); return a;
  }
  if (r.mode === 'quiz' || shut && !OPEN.has(r.mode)) { if (shut) stop(); return null; } say({ t: 'stage', s: 'page' }); const here = r.own ? { b: r.page?.book || 0, p: r.page?.page || 0, title: r.title, author: r.author, at: '', text: r.own } : await open(r.page.book, r.page.page); if (!here?.text) return null; here.title ||= r.title; here.author ||= r.author; const flash = k.decide && ((x, q) => k.decide(x, q, 'flash'));
  const a = r.mode === 'words' ? await hardWords(env, here, r.pick, flash) : r.mode === 'hadith' ? await hadiths(env, here, r.pick) : r.mode === 'people' ? await people(env, here, r.pick) : r.mode === 'explain' ? await explain(env, here, r.pick, flash) : r.mode === 'summary' ? await gist(env, here, r.pick, k.ask) : r.mode === 'compare' ? await compareBooks(env, here, r.pick, k) : r.mode === 'page' ? await askPage(env, r.q, here, r.pick, k) : null; if (!a && shut) stop(); return a;
}
/** Some prints put the words of a jurist between the brackets of the Quran. What is not a verse of the mushaf never stands between them. */
let mushaf = null; export const honest = a => { if (!mushaf) return a; const M = mushaf, plainer = t => t.replace(/﴿([^﴾]*)(﴾?)/g, (all, x, end) => { const w = x.trim().split(/\s+/).slice(0, 12).join(' '); return w.length < 3 || M.find(w)?.hits?.length ? all : `«${x}${end ? '»' : ''}`; }); const c = x => x?.quote && x.of !== 'web' ? { ...x, quote: plainer(x.quote) } : x; return { ...a, ...(a.lead && a.kind !== 'quran' && { lead: plainer(a.lead) }), ...(a.from && { from: c(a.from) }), ...(a.own && { own: c(a.own) }), points: (a.points || []).map(p => ({ ...p, cites: (p.cites || []).map(c) })) }; };
/** every source gets its number, the same place the same number */
function numbered(a) { a = honest(a); const order = new Map(); for (const c of [...(a.from ? [a.from] : []), ...(a.own ? [a.own] : []), ...(a.points || []).flatMap(p => p.cites || [])]) { const id = c.b ? c.b + '/' + c.p : c.url || c.title; if (!order.has(id)) order.set(id, order.size + 1); c.n = order.get(id); } return a; }
export async function answer(env, r, say, cost = { tokens: 0, models: [] }, shut = '') {
  if (enabled(env,r) && (!env.LIBRARY&&!env.SHELVES || r.again)) return {none:true,tired:true,cost};
  if ((env.LIBRARY || env.SHELVES) && !r.again) {
    const { M } = desk(env); await M.open().then(() => { mushaf = M; }, () => {}); const a = await ours(env, r, say, cost, shut).catch(e => { if (e.code) throw e; if (env.TRACE) console.log('ours', e.stack || e); return null; });
    if (enabled(env,r)) return {...numbered(guard(a||{none:true,tired:true})),cost};
    // a helper that found nothing on the page says so; a question goes on to the old way
    if (a && (!a.none || a.outside)) return { ...numbered(env.READY==='1'||r.mode!=='ask'?a:guard(a)), cost }; if (!a && ['words', 'hadith', 'people'].includes(r.mode) && !r.polish) return { none: true, kind: r.mode, free: true, cost };
  }
  if (shut) throw fail(shut, 429);
  const meter = metre(cost);
  const ask = async (kind, system, user, max, tell) =>
    (await think({ ...env, AI: env.AI, meter }, kind, system, user, max, tell)).text;
  let here = null, pageText = '', found = none, phrases = [], terms = [], issue = '', around = null, outside = false, law = false, field = '';
  const compare = r.mode === 'compare';

  if (PAGE.has(r.mode)) {
    here = r.own ? { b: r.page?.book || 0, p: r.page?.page || 0, title: r.title, author: r.author, at: '', text: r.own, main: true, here: true } : await open(r.page.book, r.page.page);
    here.author ||= r.author; if (!here.text) throw fail('page', 404);
    pageText = pageWindow(here, r.pick, r.deep, r.mode === 'explain' || r.mode === 'page');
    say({ t: 'stage', s: 'page' });
    const body = r.mode === 'words' ? pageText : light(r.pick ? `العبارة التي حددها القارئ: ${r.pick}\n\nالصفحة:\n${compactSource(pageText)}` : compactSource(pageText));
    if (AROUND[r.mode]) {
      const selectedWord = r.mode === 'words' && r.pick && r.pick.split(/\s+/).length < 3;
      const raw = selectedWord ? '' : await ask('quick', AROUND[r.mode], (r.mode === 'page' ? `السؤال: ${r.q}\n\n` : '') + body, 220);
      if (r.mode === 'words') {
        terms = (selectedWord ? [[r.pick, r.pick]] : raw.split('\n').map(l => l.split(/[:：]/).map(x => x.replace(/[^\p{L}\p{M}\s]/gu, '').trim()))).filter(x => x[0] && fold(here.text).includes(fold(x[0]))).map(x => [x[0], x[1] || x[0]]).slice(0, 5);
        phrases = terms.map(t => t[0]);
      } else { const plan = readPlan(raw); phrases = plan.phrases; issue = plan.issue; if (compare) { around = plan; if (issue && phrases.length < 3) phrases.push(core(issue)); if (!phrases.length) phrases = [core(r.pick || here.text.split(/[.؟!\n]/).find(x => x.trim().split(/\s+/).length > 4) || here.text.slice(0, 160)).split(' ').slice(0, 6).join(' ')]; } }
      if (phrases.length) {
        say({ t: 'stage', s: 'search', phrases });
        // one errand for each word, man or saying; three at a time is kind to the library
        const errands = async (list, go) => { const out = []; for (let i = 0; i < list.length; i += 3) out.push(...await Promise.all(list.slice(i, i + 3).map((x, k) => go(x).then(f => { f.pages.forEach(p => { p.aisle = i + k + 1; }); return f; }).catch(() => none)))); return out.reduce(join, none); };
        const shelf = cats => p => call('shamela_find', { keywords: [p], difficulty: 'easy', category_ids: cats }).then(gather).then(f => ({ ...f, pages: f.pages.slice(0, 8) }));
        const job = r.mode === 'words' ? errands(terms, ([w, k]) => call('shamela_find_scoped', { queries: [...new Set([k, w])], category_ids: [30], difficulty: 'medium', limit: 5 }).then(gather))
          : r.mode === 'people' ? errands(phrases.filter(p => p.split(' ').length > 1).slice(0, 3), shelf([26, 25]))
          : r.mode === 'hadith' ? errands(phrases.slice(0, 3), shelf([8, 9, 6]))
          : search(r, { phrases, field: around?.field || '', topics: around?.topics || [], authors: [], books: [] });
        found = await job.catch(e => { if (r.mode === 'page') return found; throw e; });
        found = { ...found, pages: found.pages.filter(p => !(p.b === here.b && (p.p === here.p || r.mode === 'compare'))) };
      }
    }
  } else {
    say({ t: 'stage', s: 'plan' });
    const own = core(r.q), life = LIFE.test(r.q), lane = lanes();
    // the plain words of the question are looked for while the plan is still being made
    const early = !r.deep && !r.scope.books.length && !r.scope.author && !r.scope.from && !r.scope.to && fold(own).split(' ').length > 1
      ? search(r, { phrases: [own], field: life ? 'تراجم' : '', topics: life ? [own] : [], authors: [], books: [] }, false, lane).catch(() => none) : Promise.resolve(none);
    const plan = readPlan(await ask('quick', PLAN, (r.before ? `سياق الحديث السابق: ${r.before}\n` : '') + (r.scope.author ? `البحث في كتب ${r.scope.author}\n` : '') + `السؤال: ${r.q}`, 380).catch(() => ''));
    if (life) { plan.field = 'تراجم'; plan.authors = []; plan.books = []; plan.outside = false; }
    outside = plan.outside; law = plan.field === 'فقه'; field = plan.field;
    if (fold(own).split(' ').length > 1 && !plan.phrases.some(p => fold(p) === fold(own))) plan.phrases.unshift(own);
    if (r.again) { plan.phrases = [...r.again, ...plan.phrases].slice(0, 6); plan.authors = []; plan.books = []; }
    if (!plan.phrases.length) plan.phrases = [own || r.q.slice(0, 80)];
    phrases = [...plan.phrases, ...plan.topics]; say({ t: 'stage', s: 'search', phrases });
    // The quick site does the work. The research service, asked at the very start, joins if it is ready soon;
    // it leads only when the reader named an author or a book, or when the site found nothing.
    const asked = plan.authors.length || plan.books.length || r.scope.author || r.scope.from || r.scope.to || r.deep;
    const pause = (ms, v) => new Promise(y => setTimeout(y, ms, v));
    const [quick, begun, slow] = await Promise.all([browse(r, plan, env).catch(e => { if (env.TRACE) console.log("browse", e.stack); return none; }), Promise.race([early, pause(1500, none)]), asked ? Promise.race([search(r, plan, r.deep, lane).catch(e => e), pause(r.deep ? 14000 : 7000, none)]) : none]);
    found = join(slow instanceof Error ? none : slow, join(quick, begun));
    if (!found.pages.length) { found = join(await early, found); if (!found.pages.length && !outside) found = await search(r, plan, r.deep, lane); }
    if (r.deep || (!found.pages.length && !outside)) {
      // a second look, led by what the first pages pointed to
      const peek = passages(found.pages, r.q, phrases, { max: 8, size: 420 }).map(w => `- ${w.src.title}: ${light(w.text).slice(0, 420)}`).join('\n');
      const extra = readPlan(await ask('quick', SECOND, `السؤال: ${r.q}\nما بُحث به: ${phrases.join('، ')}\n\nالمقاطع:\n${peek || 'لا شيء'}`, 200).catch(() => ''));
      if (extra.phrases.length) { phrases = [...phrases, ...extra.phrases]; say({ t: 'stage', s: 'search', phrases: extra.phrases }); found = join(found, await search(r, { phrases: extra.phrases, authors: plan.authors, books: plan.books }, true).catch(() => none)); }
    }
  }

  const solo = r.mode === 'summary' || r.mode === 'quiz' || r.mode === 'explain';
  // Ordinary requests use short, diverse windows. The explicit deep mode retains its wider context.
  const limit = r.deep ? 18 : compare || law ? 8 : here ? Math.max(5, terms.length) : 6;
  let picks = solo ? [] : passages(found.pages,
    (compare ? issue : r.q) + ' ' + (r.mode === 'words' ? '' : r.pick),
    r.mode === 'words' ? terms.flat() : phrases,
    { max: limit, size: r.deep ? 900 : 760, perBook: r.scope.books.length ? limit : r.deep ? 4 : 2, prefer: PREFER[field] });
  const lexicon = r.mode === 'words';
  if (!lexicon) {
    const wide = r.deep || compare ? null : widen(picks);
    const front = [...new Set([...(here?.b ? [here] : []), ...picks.map(w => w.src)])].filter(s => s.b && s.p < 900 && !(s.died > 1370)).slice(0, 14);
    await Promise.all(front.map(async s => { s.head ??= await chapter(s.b, s.p).catch(() => ''); if (kindOf(s.head, s.text, s.died) === 'editor') { s.editor = true; s.author = 'من مقدمة التحقيق'; } }));
    await wide;
    picks = picks.filter(w => kindOf(w.src.head || '') !== 'index');
  }
  if(r.mode==='ask'&&env.READY!=='1'){
    picks=picks.filter(w=>!ready({b:w.src.b,text:w.text})&&!excluded([w.src.title,w.src.author,w.src.url,w.text].join(' ')));
  }
  const texts = [...(here && !lexicon && !compare ? [{ src: here, text: pageText }] : []), ...picks];
  if (!texts.length) return { none: true, outside, cost };
  const books = new Set(found.pages.map(p => p.b));
  say({ t: 'stage', s: 'read', pages: found.pages.length + (here ? 1 : 0), books: books.size + (here ? 1 : 0), list: [...new Map(picks.map(w => [w.src.b, { b: w.src.b, p: w.src.p, title: w.src.title, author: w.src.author }])).values()].slice(0, 12) });

  const teachingPage = here ? light(compactSource(pageText)) : '';
  const sheet = texts.map((w, i) => `[${i + 1}] ${w.src.here ? 'الصفحة المفتوحة، ' : ''}${w.src.title}${w.src.editor ? ' — من مقدمة المحقق، وليس من كلام المؤلف' : (w.src.author ? ' — ' + w.src.author : '') + (w.src.died ? ' (ت ' + w.src.died + 'هـ)' : '') + (SCHOOL[w.src.cat] ? ' — ' + SCHOOL[w.src.cat] : '')}${w.src.here && w.src.head ? ' — ' + w.src.head : ''}\n${lexicon ? w.text : w.src.here ? teachingPage : light(compactSource(w.text))}`).join('\n\n');
  const want = r.q || ({ explain: 'اشرح هذه الصفحة', summary: 'لخّص هذه الصفحة', words: 'ما معاني الكلمات الغريبة هنا؟', compare: issue ? issue.replace(/[؟?]*$/, '؟') : 'ماذا قال العلماء في هذه المسألة؟', people: 'من الأعلام المذكورون هنا؟', hadith: 'ما تخريج ما ورد هنا؟', quiz: 'اختبر فهمي لهذه الصفحة' })[r.mode];
  const context = lexicon ? 'الكلمات وسياقها في الصفحة:\n' + terms.map(([w]) => { const i = here.text.indexOf(w); return `- ${w}: ${i < 0 ? '' : '…' + here.text.slice(Math.max(0, i - 60), i + 70).replace(/\s+/g, ' ') + '…'}`; }).join('\n') + '\n\n' : '';
  say({ t: 'stage', s: 'write' });
  // while the answer is being written, each quotation is looked up at once and the true ones are shown
  const shown = new Set(); let line = 0;
  const tell = r.mode === 'quiz' ? null : full => {
    const done = full.split('\n').slice(0, -1); if (done.length < line) line = 0;
    for (; line < done.length; line++) {
      const c = shown.size < 4 && readCite(done[line]), w = c && texts[c.n - 1], hit = w && proof(w, c.quote);
      if (hit && !shown.has(hit.text)) { shown.add(hit.text); say({ t: 'quote', b: w.src.b, p: w.src.p, title: w.src.title, author: w.src.author, at: w.src.at, quote: hit.text, here: !!w.src.here }); }
    }
  };
  const few = r.deep ? '' : law ? '\nاجعل لكل مذهب ورد قوله في النصوص نقطة واحدة تبدأ باسم المذهب: عند الحنفية، عند المالكية، عند الشافعية، عند الحنابلة. ثم سطر الجواب المباشر، فيه حكم كل مذهب بكلمات قليلة بلا سرد أسماء العلماء.' : ['ask', 'page'].includes(r.mode) ? '\nاكتب أربع نقاط على الأكثر، الأهم فالأهم، ثم سطر الجواب المباشر.' : '';
  // if every writer is down, what was found is still worth reading
  const raw = await ask(r.deep || r.polish ? 'deep' : 'write', MODES[r.mode] + (r.deep && r.mode === 'ask' ? WIDE : ''), `${context}${sheet}\n\n${r.before ? 'سياق الحديث السابق: ' + r.before + '\n' : ''}${r.pick ? 'العبارة التي حددها القارئ: «' + r.pick + '»\n' : ''}السؤال: ${want}${few}`, r.deep ? 1900 : 900, tell).catch(e => { if (e.code || !picks.length || !['ask', 'page', 'compare'].includes(r.mode)) throw e; return null; });
  if (raw === null) return { none: true, tired: true, seen: sources(picks), cost };
  const draft = readAnswer(raw); if (env.TRACE) cost.raw = raw;
  // «لم تذكر النصوص» is not an answer, however well it is quoted
  if (/(النصوص|المقاطع|المصادر)( المعروضة| المرقمة)? (لم|لا) |لم (يرد|تذكر|يذكر)[^.]{0,40}(النصوص|المقاطع)/.test(draft.lead)) { if (!r.again && !r.deep && r.mode === 'ask') draft.points = []; else draft.lead = ''; }
  // One more honest look, on the field's own shelves, before saying there is no answer.
  if (!draft.points.length && !outside && r.mode === 'ask' && !r.again && !r.deep) {
    say({ t: 'stage', s: 'search', phrases });
    const extra = readPlan(await ask('quick', SECOND, `السؤال: ${r.q}\nما بُحث به: ${phrases.join('، ')}\n\nالمقاطع:\n${picks.map(w => `- ${w.src.title}: ${light(w.text).slice(0, 260)}`).join('\n') || 'لا شيء'}`, 200).catch(() => ''));
    if (extra.phrases.length) { const { cost: _, ...a } = await answer(env, { ...r, again: extra.phrases }, say, cost); return { ...a, cost }; }
  }
  if (!draft.points.length) {
    return { none: true, outside, cost, seen: outside ? [] : sources(picks) };
  }

  // 1. every quotation must stand in its page, word for word
  say({ t: 'stage', s: 'check' });
  let asked = 0, kept = 0;
  for (const pt of draft.points) {
    const ok = [];
    for (const c of pt.cites.slice(0, 4)) {
      asked++;
      let w = texts[c.n - 1], hit = proof(w, c.quote);
      // Some providers omit the number. Only an unambiguous, verbatim match can repair it.
      if (!c.n && !hit) {
        const matches = texts.map(t => ({ t, found: proof(t, c.quote) })).filter(x => x.found?.exact);
        if (matches.length === 1) { w = matches[0].t; hit = matches[0].found; }
      }
      if (!hit || ok.some(o => o.quote === hit.text) || (r.mode === 'people' && w.src.here)) continue;
      kept++; ok.push({ b: w.src.b, p: w.src.p, title: w.src.title, author: w.src.author, at: w.src.at, quote: hit.text, here: !!w.src.here, cat: w.src.editor ? 0 : w.src.cat });
    }
    pt.cites = ok;
  }
  if (r.mode === 'quiz') {
    let quiz = draft.points.filter(p => p.cites.length && p.right && p.wrong.length >= 2).map(p => ({ q: tidy(p.text), right: tidy(p.right), wrong: p.wrong.slice(0, 3).map(tidy), cite: p.cites[0] }));
    const seenQuestions = new Set();
    quiz = quiz.filter(x => {
      const id = quizKey(x.q), options = [x.right, ...x.wrong].map(quizKey);
      if (!id || seenQuestions.has(id) || options.some(y => !y) || new Set(options).size !== options.length) return false;
      seenQuestions.add(id);
      return true;
    });
    if (quiz.length) { const v = readVerdicts(await ask('quick', FAIR, `الصفحة:\n${teachingPage}\n\n${quiz.map((x, i) => `${i + 1}) السؤال: ${x.q}\nالجواب: ${x.right}\nالخيارات الأخرى: ${x.wrong.join('، ')}`).join('\n\n')}`, 120)); quiz = quiz.filter((x, i) => v.get(i + 1) === true && new Set([x.right, ...x.wrong].map(light)).size === x.wrong.length + 1).slice(0, 4); }
    return quiz.length ? { quiz, stats: { asked, kept }, cost } : { none: true, cost };
  }
  const linked = draft.points.filter(p => p.cites.length && tidy(p.text));
  let points = uniqueClaims(linked.map(p => ({ text: tidy(p.text), cites: p.cites })));
  const duplicateCount = linked.length - points.length;
  // an explanation stands on the page itself, and a short answer stays short
  if (r.mode === 'explain') points = points.filter(p => p.cites.some(c => c.here));
  if (!r.deep) points = points.slice(0, 6);
  // what is explained must be on the page: the word, the man, the opening of the saying
  if (['words', 'people', 'hadith'].includes(r.mode)) { const page = ' ' + fold(here.text) + ' '; points = points.filter(p => { const head = fold(p.text.split(/[:：]/)[0]).split(' ').slice(0, 3), two = head.slice(0, 2).join(' '); return /[:：]/.test(p.text) && two.length > 1 && page.includes(r.mode === 'words' ? ' ' + two : two); }); }
  // 2. and it must really say what the sentence claims
  let dropped = draft.points.length - points.length - duplicateCount;
  if (points.length) {
    const taught = r.mode === 'explain' || r.mode === 'summary', named = ['words', 'people', 'hadith'].includes(r.mode), count = points.length;
    const by = a => !a ? '' : a === 'من مقدمة التحقيق' ? ' (كلام محقق الكتاب)' : ' (مؤلفه ' + a + ')', from = c => `الاقتباس من ${c.title}${by(c.author)}: «${light(c.quote)}»`;
    // what is taught from the page is held against the page; anything else, quotation by quotation
    // Check the lead as the last item, in the same independent pass. Missing judgments
    // never authorize a claim. Do not spend another generation just to repeat one point.
    const lead = draft.lead && !compare && !named && points.length > 1 ? draft.lead : '';
    let leads = false; const spoke = !!draft.lead;
    const judge = async (list, summary = '') => {
      if (taught) {
        const lines = list.map(p => p.text);
        if (summary) lines.push(summary);
        const v = await ask('quick', FAITHFUL, `الصفحة من ${here.title}${by(here.author)}:\n${teachingPage}\n\nالنقاط:\n${lines.map((text, i) => `${i + 1}) ${text}`).join('\n')}`, 120).then(readVerdicts);
        if (summary) leads = v.get(lines.length) === true;
        return list.map((p, i) => ({ p, ok: v.get(i + 1) === true }));
      }
      const pairs = list.flatMap((p, i) => p.cites.map(c => ({ i, c })));
      const lines = pairs.map(({ i, c }, k) => `${k + 1}) الكلام: ${list[i].text}\n${from(c)}`);
      if (summary) lines.push(`${lines.length + 1}) الخلاصة: ${summary}`);
      const check = summary ? JUDGE + '\nاحكم أيضًا على رقم الخلاصة الأخير. لا تقبلها إلا إذا ثبتت كلها من الأزواج المقبولة بلا زيادة أو ترجيح.' : JUDGE;
      const v = await ask('quick', check, `السؤال: ${want}\n\n${lines.join('\n\n')}`, 220).then(readPairs);
      if (summary) leads = v.get(lines.length) === 'نعم';
      return list.map((p, i) => {
        const mine = pairs.map((x, k) => ({ ...x, v: v.get(k + 1) })).filter(x => x.i === i);
        const cites = mine.filter(x => x.v === 'نعم' || x.v === 'جزء').map(x => x.c);
        return { p: cites.length ? { ...p, cites } : p, ok: mine.some(x => x.v === 'نعم') };
      });
    };
    const sound = (lead, list) => ask('quick', SOUND, `السؤال: ${want}\n\nالجواب القصير: ${lead}\n\n${taught ? 'الصفحة:\n' + teachingPage : 'النقاط:\n' + list.map(p => `- ${p.text} («${light(p.cites[0].quote)}»)`).join('\n')}`, 12).then(t => t.trim() === 'نعم', () => false);
    const weigh = list => ask('quick', WEIGH, `ما في الصفحة (${here.title}${here.author ? '، ' + here.author : ''}):\n${(r.pick ? r.pick + '\n' : '') + teachingPage.slice(0, 2600)}\n\nالنقاط من الكتب الأخرى:\n${list.map((p, i) => `${i + 1}) ${p.text}`).join('\n')}`, 260).then(readWeights);
    // Only compare verified points. Weighing a discarded draft would repeat the open page.
    // a claim nobody could check is not shown: the passages themselves are
    const verdict = await judge(points, lead).catch(e => { if (e.code || !picks.length || taught || named) throw e; return null; });
    if (!verdict) return { none: true, tired: true, seen: sources(picks), cost };
    let scale;
    if (!leads) draft.lead = '';
    const bad = verdict.filter(x => !x.ok).map(x => x.p); let fine = verdict.filter(x => x.ok).map(x => x.p);
    if (env.TRACE) cost.cut = bad.map(p => p.text + ' «' + p.cites[0].quote + '»');
    // a true quotation under a careless sentence: the sentence is written again from the quotation alone, and judged again
    if (bad.length && fine.length < 2 && !taught && !named) {
      const loose = bad.flatMap(p => p.cites.map(c => ({ text: '', cites: [c] }))).filter(p => !fine.some(f => f.cites.some(c => c.quote === p.cites[0].quote))).slice(0, 5);
      const again = loose.length ? await ask('quick', MEND, `السؤال: ${want}\n\n${loose.map((p, i) => `${i + 1}) ${from(p.cites[0])}`).join('\n\n')}`, 380).then(readMended, () => new Map()) : new Map();
      const list = loose.map((p, i) => ({ ...p, text: tidy(again.get(i + 1) || '') })).filter(p => p.text.length > 8);
      if (list.length) { const saved = (await judge(list)).filter(x => x.ok).map(x => x.p); fine = [...fine, ...saved]; if (env.TRACE) cost.mended = saved.map(p => p.text); }
    }
    const changed = bad.length > 0 || dropped > 0 || verdict.some(({ p }, i) => p.cites.length !== points[i].cites.length);
    if (changed && !leads) draft.lead = '';
    points = named ? fine : merge(fine); dropped += Math.max(0, count - fine.length);
    if (compare) {
      scale = points.length ? await weigh(points) : readWeights('');
      // words may look alike while the matter is another: such a point is not a comparison
      const kin = points.map((p, i) => ({ p, tag: scale.tag.get(i + 1) || '' })).filter(x => x.tag && x.tag !== 'أجنبي');
      if (kin.length < points.length) { dropped += points.length - kin.length; points = kin.map(x => x.p); scale = { tag: new Map(kin.map((x, i) => [i + 1, x.tag])), lead: '' }; }
      draft.lead = scale.lead;
    }
    // the short answer may only say what survived
    else if (points.length > 1 && !draft.lead && spoke && !named && !taught) draft.lead = await ask('quick', GIST, `السؤال: ${want}\n\n${points.map(p => `- ${p.text} (${p.cites[0].title}: «${light(p.cites[0].quote)}»)`).join('\n')}`, 220).then(async lead => (lead = tidy(lead)) && await sound(lead, points) ? lead : '').catch(() => '');
    // «ويرى» belongs after another point, never at the head of one standing alone
    points = points.map((p, i) => { const tag = compare && scale.tag.get(i + 1), text = tag || i === 0 ? p.text.replace(/^و(?=(?:يرى|يذكر|يشير|يقول|يبيّ?ن|ينقل|يؤكد|يعدّ?|يُعدّ?|قال|ذكر|نقل|أشار|جاء|ورد|عند|في|كره|يكره)\s)/, '') : p.text; const said = named ? text : school(text, p.cites); return { ...p, text: tag ? `${tag}: ${said}` : said }; });
  }
  if (!points.length) {
    return { none: true, outside, cost, seen: outside ? [] : sources(picks) };
  }
  const order = new Map(); for (const p of points) for (const c of p.cites) { const id = c.b + '/' + c.p; if (!order.has(id)) order.set(id, order.size + 1); c.n = order.get(id); delete c.cat; }
  return { lead: tidy(draft.lead), points, follow: [...new Set(draft.follow.map(tidy).filter(x => x && x.length <= 180 && quizKey(x) !== quizKey(want)))].slice(0, 3), stats: { pages: found.pages.length + (here ? 1 : 0), books: books.size + (here ? 1 : 0), quotes: points.reduce((n, p) => n + p.cites.length, 0), asked, kept, dropped }, seen: sources(picks).filter(s => !order.has(s.b + '/' + s.p)).slice(0, 8), cost };
}
const sources = picks => [...new Map(picks.map(w => [w.src.b + '/' + w.src.p, { b: w.src.b, p: w.src.p, title: w.src.title, author: w.src.author, at: w.src.at, text: w.text.slice(0, 320) }])).values()].slice(0, 10);

// Cloudflare's own models are the last resort, and never past a share of the daily free allowance
const today = () => new Date().toISOString().slice(0, 10);
const room = async env => { const row = await env.DB.prepare("SELECT n FROM uses WHERE day=?1 AND who='neurons'").bind(today()).first(); return 1 - (row?.n || 0) / (+env.HOUSE_NEURONS || 40000); };
const burn = (env, n) => n ? env.DB.prepare("INSERT INTO uses(day,who,n) VALUES(?1,'neurons',?2) ON CONFLICT(day,who) DO UPDATE SET n=n+?2").bind(today(), Math.ceil(n)).run() : null;

// A question is counted only when its answer is in hand, and once, however often it is opened that day.
// Before the work begins nothing is taken: a phone that loses its line, a tired server and a question without an answer cost the reader nothing.
// The reader's day begins at midnight in Amman (three hours before Greenwich, summer and winter); the house's own share follows Cloudflare's day.
const here_ = () => new Date(Date.now() + 10800000).toISOString().slice(0, 10);
const count = async (env, who) => (await env.DB.prepare('SELECT n FROM uses WHERE day=?1 AND who=?2').bind(here_(), who).first())?.n || 0;
async function admit(env, device, open_) {
  if (open_) { if (await bump(env, `free:${device}`) > (+env.FREE || 80)) throw fail('full', 429); return; }
  // work begun and left again and again is still work: a wide limit that an ordinary reader never meets
  if (await bump(env, `try:${device}`) > (+env.TRIES || 20) || (await bump(env, 'all') > (+env.PER_DAY || 5000) && !env.OWN)) throw fail('full', 429);
}
/** A place among the questions of the day is held while the work goes on, in one step that two requests at once cannot both pass. Before this, ten questions sent
 * together were all let in, since each looked at the count before any had raised it (2026-12-26). Nothing is taken until the answer is in hand; a place held by work
 * that was cut off falls free by itself after two minutes and a half. */
const hold = async (env, device, id, cap) => { const now_ = Math.floor(Date.now() / 1000), me = `w:${device}:${id}`; return !!(await env.DB.prepare(`INSERT INTO uses(day,who,n) SELECT ?1,?2,?3 WHERE COALESCE((SELECT n FROM uses WHERE day=?1 AND who=?4),0)
  + (SELECT COUNT(*) FROM uses WHERE day=?1 AND who>?5 AND who<?6 AND who<>?2 AND n>?3-150) < ?7 ON CONFLICT(day,who) DO UPDATE SET n=excluded.n RETURNING n`).bind(here_(), me, now_, `d:${device}`, `w:${device}:`, `w:${device};`, cap).first()); };
const drop = (env, device, id) => env.DB.prepare('DELETE FROM uses WHERE day=?1 AND who=?2').bind(here_(), `w:${device}:${id}`).run().catch(() => {});
async function charge(env, device, cap, paper) {
  const first = await bump(env, paper) === 1;
  return Math.max(0, cap - (first ? await bump(env, `d:${device}`) : await count(env, `d:${device}`)));
}
const leftOf = async (env, device, cap) => Math.max(0, cap - await count(env, `d:${device}`));
/** A phone may be given a new name again and again; the net it speaks from may not. Only a fingerprint that changes every day is counted, never the address. */
async function sameNet(env, ip) { if (!ip) return; if (await bump(env, 'net:' + (await hash(['net', here_(), ip])).slice(0, 24)) > (+env.PER_NET || 120)) throw fail('full', 429); }
// Counts of what went wrong, by day and kind. Never the question, never who asked.
const note = (env, what) => env.DB.prepare('INSERT INTO uses(day,who,n) VALUES(?1,?2,1) ON CONFLICT(day,who) DO UPDATE SET n=n+1').bind(today(), 'log:' + what).run().catch(() => {});
const bump = async (env, who) => (await env.DB.prepare('INSERT INTO uses(day,who,n) VALUES(?1,?2,1) ON CONFLICT(day,who) DO UPDATE SET n=n+1 RETURNING n').bind(here_(), who).first())?.n || 0;
// The same question already being answered (a phone that lost its connection asks again): wait for that answer.
async function running(env, id, wait = 60000) {
  const row = await env.DB.prepare('SELECT n FROM uses WHERE day=?1 AND who=?2').bind(today(), 'run:' + id).first();
  if (!row || row.n < now() - 75) return null;
  for (let t = 0; t < wait; t += 1500) {
    await new Promise(r => setTimeout(r, 1500));
    const done = await env.DB.prepare('SELECT body FROM answers WHERE id=?1 AND made>?2').bind(id, now() - 120 * DAY).first();
    if (done) return done;
    if (!(await env.DB.prepare('SELECT n FROM uses WHERE day=?1 AND who=?2').bind(today(), 'run:' + id).first())) return null;
  }
  return null;
}
const SHARE = env => +env.PER_DEVICE || 4;
const now = () => Math.floor(Date.now() / 1000);
// one good answer serves everyone who asks the same thing
// Keep numbers, negation, word order and inflections. Stemming is useful for search,
// but unsafe for answer reuse (e.g. two dates, or singular versus plural).
const questionKey = q => q.normalize('NFC').replace(/[؟?!.]+$/u, '').trim().replace(/^(ما حكم|هل يجوز) /, 'حكم ');
const idOf = (r,env={}) => hash([VERSION, ...(['ask','words','explain','page'].includes(r.mode)?[22,env.CONTEXT_RANK||'']:[]), ...(r.mode==='ask'?[revision,enabled(env,r),env.EXTRA_REVIEW||'',env.FIQH_INDEX||'',env.ANCHORS60||'',env.PAIRED60||'',env.REPAIR60||'',env.REVIEW40||'',env.HEAD_INDEX||'',env.VOICE_INDEX||'',env.QUOTE_LINKS||'',env.INDEX_EDITION||'']:[]), r.mode, questionKey(r.q), r.page, r.pick, r.deep, r.scope, r.before, r.page && r.author, ...(r.heirs ? [r.heirs, r.sum] : [])]);
const keep = (env, id, r, a) => env.DB.prepare('INSERT INTO answers(id,made,body,ask,grade,hits) VALUES(?1,?2,?3,?4,?5,1) ON CONFLICT(id) DO UPDATE SET made=?2,body=?3,grade=?5').bind(id, now(), JSON.stringify(a), r.own ? '' : JSON.stringify(r), r.deep || r.polish ? 2 : 1).run();

let strong = null;
// A reader says that an answer is wrong or improper. Two different readers are enough for it to be thought out anew.
async function flag(req, env, device) {
  const t = await req.text(); if (t.length > 14000) throw fail('long', 413);
  const b = JSON.parse(t), r = read(b.ask || {}); if (!['matter', 'wrong', 'improper', 'other'].includes(b.reason)) throw fail('request', 400);
  if (await bump(env, `flag:${device}`) > 12) throw fail('full', 429);
  const id = await idOf(r,env), who = (await hash([device, id])).slice(0, 20);
  await env.DB.prepare('INSERT OR IGNORE INTO flags(id,who,made,reason,q,lead) VALUES(?1,?2,?3,?4,?5,?6)').bind(id, who, now(), b.reason, String(r.q || r.mode).slice(0, 700), String(b.lead || '').slice(0, 1500)).run();
  if ((await env.DB.prepare('SELECT COUNT(*) AS n FROM flags WHERE id=?1').bind(id).first()).n >= 2) {
    const was = await env.DB.prepare('SELECT body FROM answers WHERE id=?1').bind(id).first().catch(() => null); let of = null, hint; try { const a=JSON.parse(was.body); of=a.of; hint=a.researchHint; } catch { /* gone already */ }
    await env.DB.prepare('DELETE FROM answers WHERE id=?1').bind(id).run(); const bank = env.BANK || bankOf(env); if (bank&&hint) await bank('forget',{...hint,id}).catch(()=>{}); if (bank) for (const x of [id, of].filter(Boolean)) await bank('drop', { id: x }).catch(() => {}); }
}
export async function handle(req, env, ctx) {
  const url = new URL(req.url), json = (o, status = 200) => Response.json(o, { status, headers: { 'cache-control': 'no-store', 'X-Waqti-Version': RELEASE } });
  if (req.method === 'GET' && url.pathname === '/v1/ask') {
    // after the shared key is set, this tells which of Google's models answer to it
    if (env.FORTY!=='1' && env.GEMINI_KEY && !(strong?.until > Date.now())) strong = { until: Date.now() + 600000, say: await probe(env.GEMINI_KEY).then(m => [...m.deep, ...m.write], e => e.code || 'busy') };
    const who = req.headers.get('x-device') || '', used = /^[\w-]{16,64}$/.test(who) ? await count(env, `d:${who}`) : 0;
    return json({ ok: true, cap: SHARE(env), left: Math.max(0, SHARE(env) - used), version: VERSION, strong: env.FORTY!=='1' && env.GEMINI_KEY ? strong.say : false });
  }
  if (req.method !== 'POST' || !['/v1/ask', '/v1/key', '/v1/flag'].includes(url.pathname)) return json({ error: 'where' }, 404);
  const device = req.headers.get('x-device') || '', key = req.headers.get('x-key') || '';
  if (!/^[\w-]{16,64}$/.test(device)) return json({ error: 'device' }, 400);
  if (key && !/^[\w.-]{20,200}$/.test(key)) return json({ error: 'key' }, 400);
  if (url.pathname === '/v1/key') { if (!key) return json({ error: 'key' }, 400); try { return json({ ok: true, ...await probe(key) }); } catch (e) { return json({ error: e.code || 'busy' }, e.code === 'key' ? 400 : 503); } }
  if (url.pathname === '/v1/flag') { try { await flag(req, env, device); return json({ ok: true }); } catch (e) { return json({ error: e.code || 'request' }, e.status || 400); } }
  let r; try { const t = await req.text(); if (t.length > 24000) throw fail('long', 413); r = read(JSON.parse(t)); } catch (e) { return json({ error: e.code || 'request' }, e.status || 400); }
  // a reader's own key is used for this one request and never written down
  const mine = key && !enabled(env,r) ? { AI: env.AI, DB: env.DB, LIBRARY: env.LIBRARY, SHELVES: env.SHELVES, STACKS: env.STACKS, GROQ_KEY: env.GROQ_KEY, TRACE: env.TRACE, GEMINI_KEY: key, OWN: true, naps: new Map() } : env;
  const id = await idOf(r,env), { readable, writable } = new TransformStream(), w = writable.getWriter(), enc = new TextEncoder();
  const say = o => w.write(enc.encode('data: ' + JSON.stringify(o) + '\n\n')).catch(() => {});
  ctx.waitUntil((async () => {
    let mark = false, held = ''; const free_ = async () => { if (held) { const h = held; held = ''; await drop(env, device, h); } }, t0 = Date.now(), cap = SHARE(env), paper = `o:${device}:${id.slice(0, 20)}`, beat = setInterval(() => w.write(enc.encode(': still here\n\n')).catch(() => {}), 9000);
    try {
      // an answer already paid for today is opened again for nothing
      const paid = !r.own && await count(env, paper) > 0, open_ = OPEN.has(r.mode), place = r.own ? `${id.slice(0, 20)}${t0}` : id.slice(0, 20); if (!paid && !open_ && await hold(env, device, place, cap)) held = place; const over = !paid && !held && (!open_ || await count(env, `d:${device}`) >= cap); if (held) await sameNet(env, req.headers.get('cf-connecting-ip'));
      const kept = () => env.DB.prepare('UPDATE answers SET hits=hits+1 WHERE id=?1 AND made>?2 RETURNING body').bind(id, now() - 120 * DAY).first();
      const ready = !r.own && (await kept() || await running(env, id));
      if (ready) { const raw = JSON.parse(ready.body), a = r.mode==='ask'&&env.READY!=='1'?guard(raw):raw; delete a.researchHint; if (over && !a.free) throw fail('yours', 429); const left = a.free ? await leftOf(env, device, cap) : await charge(env, device, cap, paper); await free_(); await say({ t: 'answer', cached: true, ...a, left }); return; }
      // when his questions of the day are over, or the house has spent its share, what costs nothing is still open to him
      const house = await room(env), shut = over ? 'yours' : house <= 0 && (enabled(mine,r) || !mine.GEMINI_KEY && !mine.GROQ_KEY) ? 'spent' : ''; if (!paid || shut) await admit(mine, device, shut || OPEN.has(r.mode));
      if (!r.own) { await env.DB.prepare('INSERT INTO uses(day,who,n) VALUES(?1,?2,?3) ON CONFLICT(day,who) DO UPDATE SET n=?3').bind(today(), 'run:' + id, now()).run(); mark = true; }
      const usage = { tokens: 0, models: [] };
      // near the end of the free share the lighter writer takes over, so the day ends later
      const { cost, ...a } = await answer(house > 0 || shut ? { ...mine, AI: mine.AI, DB: env.DB, ...(house < .3 && !mine.LADDER && { thrift: true }) } : { ...mine, AI: null, DB: env.DB }, r, say, usage, shut)
        .finally(() => burn(env, usage.house));
      if (env.TRACE) console.log(JSON.stringify({ ...cost, raw: undefined }));
      if (usage.finder) await note(env,'finder-'+usage.finder.why);
      // the answer is kept first, then counted: if the line breaks here, it opens at the next asking
      if (a.free === undefined && !a.none && (usage.house || 0) < 5 && a.kind) a.free = true; if (!a.none && !r.own && r.mode !== 'heirs' && (!enabled(env,r)||a.free||a.level==='sure'&&!r.before&&!grave(r.q)&&!PASSING.test(r.q))) {
        if(usage.hint&&env.BANK&&!await env.DB.prepare('SELECT 1 FROM flags WHERE id=?1').bind(id).first().catch(()=>true)) {
          a.researchHint=usage.hint;
          await env.BANK('learn',{...usage.hint,id}).catch(()=>{});
        }
        await keep(env, id, r, a).catch(() => {}); if (usage.sig && a.level === 'sure' && !a.kind && !a.of) await env.BANK('put', { id, q: r.q.slice(0, 1200), sig: usage.sig, ans: {...a,revision} }).catch(() => {}); }
      const left = a.none || a.free ? await leftOf(env, device, cap) : await charge(env, device, cap, r.own ? `${paper}:${t0}` : paper); await free_();
      delete a.researchHint;
      await say({ t: 'answer', left, ...a });
      await note(env, a.tired ? 'tired' : a.outside ? 'outside' : a.none ? 'none' : a.kind ? 'tool ' + a.kind : a.level || 'ok'); await note(env, 'sec' + Math.min(60, 5 * Math.ceil((Date.now() - t0) / 5000)));
    } catch (e) {
      if (env.TRACE) console.log(e.stack || e);
      await free_(); const code = e.code || (/^shamela/.test(e.message) ? 'books' : /^think/.test(e.message) ? 'busy' : 'broken');
      await say({ t: 'error', code }); if (code !== 'yours') await note(env, code);
    } finally {
      await free_(); clearInterval(beat);
      if (mark) await env.DB.prepare('DELETE FROM uses WHERE day=?1 AND who=?2').bind(today(), 'run:' + id).run().catch(() => {}); await w.close().catch(() => {}); }
  })());
  return new Response(readable, { headers: { 'content-type': 'text/event-stream; charset=utf-8', 'cache-control': 'no-store', 'X-Waqti-Version': RELEASE, 'x-accel-buffering': 'no' } });
}

// at night what is left of the free allowance rewrites the most asked answers with the strongest model
export async function polish(env, count = 2) {
  const day = new Date(Date.now() - 7 * DAY * 1000).toISOString().slice(0, 10);
  await env.DB.batch([env.DB.prepare('DELETE FROM uses WHERE day<?').bind(day), env.DB.prepare('DELETE FROM answers WHERE made<?').bind(now() - 150 * DAY), env.DB.prepare('DELETE FROM flags WHERE made<?').bind(now() - 150 * DAY)]);
  if (env.FORTY==='1'||!env.GEMINI_KEY || env.POLISH !== '1') return 0;
  env = { ...env, AI: null, DB: env.DB };
  const rows = (await env.DB.prepare("SELECT id,ask,body FROM answers WHERE grade=1 AND hits>=5 AND ask<>'' ORDER BY hits DESC LIMIT ?").bind(count).all()).results;
  let done = 0;
  for (const row of rows) {
    try {
      const r = JSON.parse(row.ask), old = JSON.parse(row.body), { cost, ...a } = await answer(env, { ...r, deep: r.mode === 'ask', polish: true }, () => {});
      const size = x => (x.points || []).length + (x.quiz || []).length;
      // kept only when it proves at least as much as the one it replaces
      if (!a.none && size(a) >= Math.min(size(old), 3)) { await keep(env, row.id, { ...r, polish: true }, a); done++; }
      else await env.DB.prepare('UPDATE answers SET grade=2 WHERE id=?').bind(row.id).run();
    } catch (e) { if (env.TRACE) console.log(e.stack || e); break; }
  }
  return done;
}

export default { fetch: handle, scheduled: (_, env, ctx) => ctx.waitUntil(polish(env)) };
