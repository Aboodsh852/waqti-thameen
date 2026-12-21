// «اسأل الكتب»: answers made only of passages that exist, each one checked against its page.
import { call, chapter, gather, kindOf, open } from './shamela.mjs';
import { compactSource, core, fold, light, locate, merge, passages, tidy } from './text.mjs';
import { AROUND, FAIR, FAITHFUL, GIST, JUDGE, MEND, MODES, PLAN, SECOND, SOUND, WEIGH, WIDE, probe, readAnswer, readCite, readMended, readPairs, readPlan, readVerdicts, readWeights, think } from './think.mjs';

const RELEASE = '2.5.0'; // Independent of the answer cache schema.
const VERSION = 11, DAY = 86400, MODE = new Set(Object.keys(MODES)), PAGE = new Set(['page', 'explain', 'summary', 'words', 'compare', 'people', 'hadith', 'quiz']);
const cut = (v, n) => typeof v === 'string' ? v.replace(/\s+/g, ' ').trim().slice(0, n) : '';
const int = v => Number.isInteger(v) && v > 0 && v < 1e9 ? v : 0;
const fail = (code, status = 400) => Object.assign(new Error(code), { code, status });

function read(d) {
  const q = cut(d.q, 600), mode = MODE.has(d.mode) ? d.mode : 'ask', s = d.scope || {};
  const page = d.page && int(d.page.book) && int(d.page.page) ? { book: int(d.page.book), page: int(d.page.page) } : null;
  const own = typeof d.text === 'string' ? d.text.trim().slice(0, 7000) : '', pick = cut(d.pick, 900);
  if (PAGE.has(mode) && !page && !own) throw fail('page');
  if ((mode === 'ask' || mode === 'page') && fold(q).length < 2) throw fail('question');
  return { q, mode, page, own, pick, deep: !!d.deep, title: cut(d.title, 120), author: cut(d.author, 80),
    scope: { books: (Array.isArray(s.books) ? s.books : []).map(int).filter(Boolean).slice(0, 20), cats: (Array.isArray(s.cats) ? s.cats : []).map(int).filter(Boolean).slice(0, 12), author: cut(s.author, 80), from: int(s.from), to: int(s.to) },
    before: cut(d.before, 700) };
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

async function search(r, plan, more) {
  const s = r.scope, strict = s.books.length || s.author || s.from || s.to;
  if (strict) return gather(await call('shamela_find_scoped', { queries: [...plan.phrases, ...(plan.topics || [])], difficulty: 'hard', limit: 12, ...(s.books.length && { book_ids: s.books }), ...(s.author && { author_names: [s.author] }), ...(s.cats.length && { category_ids: s.cats }), ...(s.from && { date_from: s.from }), ...(s.to && { date_to: s.to }) }));
  const named = plan.authors?.length || plan.books?.length;
  const find = (keywords, cats) => call('shamela_find', { keywords, difficulty: more ? 'hard' : 'medium', ...(cats.length && { category_ids: cats }), ...(plan.authors?.length && { author_queries: plan.authors }), ...(plan.books?.length && { book_queries: plan.books }) }).then(gather);
  // the whole library with the likely wordings, then the field's own shelves with nothing but the name of the matter
  const jobs = [find(plan.phrases, s.cats)];
  if (!s.cats.length && !named && plan.topics?.length) for (const g of AISLES[plan.field] || []) jobs.push(find(plan.topics, g));
  const got = await Promise.allSettled(jobs), fine = got.filter(g => g.status === 'fulfilled').map(g => g.value);
  if (!fine.length) throw got[0].reason;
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
export async function answer(env, r, say, cost = { tokens: 0, models: [] }) {
  const meter = (house, model, used, ms) => {
    cost.tokens += used;
    if (house === 'cloudflare') cost.house = (cost.house || 0) + used;
    cost.models.push(model.split('/').pop() + ':' + ms);
  };
  const ask = async (kind, system, user, max, tell) =>
    (await think({ ...env, AI: env.AI, meter }, kind, system, user, max, tell)).text;
  let here = null, pageText = '', found = none, phrases = [], terms = [], issue = '', around = null, outside = false, law = false;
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
    const plan = readPlan(await ask('quick', PLAN, (r.before ? `سياق الحديث السابق: ${r.before}\n` : '') + (r.scope.author ? `البحث في كتب ${r.scope.author}\n` : '') + `السؤال: ${r.q}`, 380).catch(() => ''));
    outside = plan.outside; law = plan.field === 'فقه';
    const own = core(r.q); if (fold(own).split(' ').length > 1 && !plan.phrases.some(p => fold(p) === fold(own))) plan.phrases.unshift(own);
    if (!plan.phrases.length) plan.phrases = [own || r.q.slice(0, 80)];
    phrases = [...plan.phrases, ...plan.topics]; say({ t: 'stage', s: 'search', phrases });
    found = await search(r, plan, r.deep);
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
    { max: limit, size: r.deep ? 760 : 480, perBook: r.scope.books.length ? limit : r.deep ? 4 : 2 });
  const lexicon = r.mode === 'words';
  if (!lexicon) {
    const front = [...new Set([...(here?.b ? [here] : []), ...picks.map(w => w.src)])].filter(s => s.b && s.p < 900 && !(s.died > 1370)).slice(0, 14);
    await Promise.all(front.map(async s => { s.head = await chapter(s.b, s.p).catch(() => ''); if (kindOf(s.head, s.text, s.died) === 'editor') { s.editor = true; s.author = 'من مقدمة التحقيق'; } }));
    picks = picks.filter(w => kindOf(w.src.head || '') !== 'index');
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
  const raw = await ask(r.deep || r.polish ? 'deep' : 'write', MODES[r.mode] + (r.deep && r.mode === 'ask' ? WIDE : ''), `${context}${sheet}\n\n${r.before ? 'سياق الحديث السابق: ' + r.before + '\n' : ''}${r.pick ? 'العبارة التي حددها القارئ: «' + r.pick + '»\n' : ''}السؤال: ${want}${few}`, r.deep ? 1900 : 900, tell);
  const draft = readAnswer(raw); if (env.TRACE) cost.raw = raw;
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
    let leads = false;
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
    const verdict = await judge(points, lead);
    let scale;
    if (!leads) draft.lead = '';
    const bad = verdict.filter(x => !x.ok).map(x => x.p); let fine = verdict.filter(x => x.ok).map(x => x.p);
    if (env.TRACE) cost.cut = bad.map(p => p.text + ' «' + p.cites[0].quote + '»');
    // a true quotation under a careless sentence: the sentence is written again from the quotation alone, and judged again
    if (bad.length && fine.length < 3 && !taught && !named) {
      const loose = bad.flatMap(p => p.cites.map(c => ({ text: '', cites: [c] }))).filter(p => !fine.some(f => f.cites.some(c => c.quote === p.cites[0].quote))).slice(0, 5);
      const again = loose.length ? await ask('quick', MEND, `السؤال: ${want}\n\n${loose.map((p, i) => `${i + 1}) ${from(p.cites[0])}`).join('\n\n')}`, 380).then(readMended, () => new Map()) : new Map();
      const list = loose.map((p, i) => ({ ...p, text: tidy(again.get(i + 1) || '') })).filter(p => p.text.length > 8);
      if (list.length) { const saved = (await judge(list)).filter(x => x.ok).map(x => x.p); fine = [...fine, ...saved]; if (env.TRACE) cost.mended = saved.map(p => p.text); }
    }
    const changed = bad.length > 0 || dropped > 0 || verdict.some(({ p }, i) => p.cites.length !== points[i].cites.length);
    if (changed) draft.lead = '';
    points = named ? fine : merge(fine); dropped += Math.max(0, count - fine.length);
    if (compare) {
      scale = points.length ? await weigh(points) : readWeights('');
      // words may look alike while the matter is another: such a point is not a comparison
      const kin = points.map((p, i) => ({ p, tag: scale.tag.get(i + 1) || '' })).filter(x => x.tag && x.tag !== 'أجنبي');
      if (kin.length < points.length) { dropped += points.length - kin.length; points = kin.map(x => x.p); scale = { tag: new Map(kin.map((x, i) => [i + 1, x.tag])), lead: '' }; }
      draft.lead = scale.lead;
    }
    // the short answer may only say what survived
    else if (points.length > 1 && changed && !named && !taught) draft.lead = await ask('quick', GIST, `السؤال: ${want}\n\n${points.map(p => `- ${p.text} (${p.cites[0].title}: «${light(p.cites[0].quote)}»)`).join('\n')}`, 220).then(async lead => (lead = tidy(lead)) && await sound(lead, points) ? lead : '').catch(() => '');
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
const room = async env => { const row = await env.DB.prepare("SELECT n FROM uses WHERE day=?1 AND who='house'").bind(new Date().toISOString().slice(0, 10)).first(); return (row?.n || 0) < (+env.HOUSE_TOKENS || 500000); };
const burn = (env, n) => n ? env.DB.prepare("INSERT INTO uses(day,who,n) VALUES(?1,'house',?2) ON CONFLICT(day,who) DO UPDATE SET n=n+?2").bind(new Date().toISOString().slice(0, 10), n).run() : null;

async function spend(env, device, cap) {
  const day = new Date().toISOString().slice(0, 10), all = +env.PER_DAY || 5000;
  const [a, b] = await env.DB.batch([`d:${device}`, 'all'].map(k => env.DB.prepare('INSERT INTO uses(day,who,n) VALUES(?1,?2,1) ON CONFLICT(day,who) DO UPDATE SET n=n+1 RETURNING n').bind(day, k)));
  const mine = a.results[0].n, total = b.results[0].n;
  if (mine > cap) throw fail('yours', 429);
  if (total > all && !env.OWN) throw fail('full', 429);
  return cap - mine;
}
// a question that failed on our side is given back
const refund = (env, device) => env.DB.prepare("UPDATE uses SET n=n-1 WHERE day=?1 AND who=?2 AND n>0").bind(new Date().toISOString().slice(0, 10), `d:${device}`).run();
const FOUR = env => +env.PER_DEVICE || 4;
const now = () => Math.floor(Date.now() / 1000);
// one good answer serves everyone who asks the same thing
// Keep numbers, negation, word order and inflections. Stemming is useful for search,
// but unsafe for answer reuse (e.g. two dates, or singular versus plural).
const questionKey = q => q.normalize('NFC').replace(/[؟?!.]+$/u, '').trim().replace(/^(ما حكم|هل يجوز) /, 'حكم ');
const idOf = r => hash([VERSION, r.mode, questionKey(r.q), r.page, r.pick, r.deep, r.scope, r.before, r.page && r.author]);
const keep = (env, id, r, a) => env.DB.prepare('INSERT INTO answers(id,made,body,ask,grade,hits) VALUES(?1,?2,?3,?4,?5,1) ON CONFLICT(id) DO UPDATE SET made=?2,body=?3,grade=?5').bind(id, now(), JSON.stringify(a), r.own ? '' : JSON.stringify(r), r.deep || r.polish ? 2 : 1).run();

let strong = null;
export async function handle(req, env, ctx) {
  const url = new URL(req.url), json = (o, status = 200) => Response.json(o, { status, headers: { 'cache-control': 'no-store', 'X-Waqti-Version': RELEASE } });
  if (req.method === 'GET' && url.pathname === '/v1/ask') {
    // after the shared key is set, this tells which of Google's models answer to it
    if (env.GEMINI_KEY && !(strong?.until > Date.now())) strong = { until: Date.now() + 600000, say: await probe(env.GEMINI_KEY).then(m => [...m.deep, ...m.write], e => e.code || 'busy') };
    const who = req.headers.get('x-device') || '', used = /^[\w-]{16,64}$/.test(who) ? (await env.DB.prepare('SELECT n FROM uses WHERE day=?1 AND who=?2').bind(new Date().toISOString().slice(0, 10), `d:${who}`).first())?.n || 0 : 0;
    return json({ ok: true, cap: FOUR(env), left: Math.max(0, FOUR(env) - used), version: VERSION, strong: env.GEMINI_KEY ? strong.say : false });
  }
  if (req.method !== 'POST' || !['/v1/ask', '/v1/key'].includes(url.pathname)) return json({ error: 'where' }, 404);
  const device = req.headers.get('x-device') || '', key = req.headers.get('x-key') || '';
  if (!/^[\w-]{16,64}$/.test(device)) return json({ error: 'device' }, 400);
  if (key && !/^[\w.-]{20,200}$/.test(key)) return json({ error: 'key' }, 400);
  if (url.pathname === '/v1/key') { if (!key) return json({ error: 'key' }, 400); try { return json({ ok: true, ...await probe(key) }); } catch (e) { return json({ error: e.code || 'busy' }, e.code === 'key' ? 400 : 503); } }
  let r; try { const t = await req.text(); if (t.length > 24000) throw fail('long', 413); r = read(JSON.parse(t)); } catch (e) { return json({ error: e.code || 'request' }, e.status || 400); }
  // a reader's own key is used for this one request and never written down
  const mine = key ? { AI: env.AI, DB: env.DB, GROQ_KEY: env.GROQ_KEY, TRACE: env.TRACE, GEMINI_KEY: key, OWN: true, naps: new Map() } : env;
  const id = await idOf(r), { readable, writable } = new TransformStream(), w = writable.getWriter(), enc = new TextEncoder();
  const say = o => w.write(enc.encode('data: ' + JSON.stringify(o) + '\n\n')).catch(() => {});
  ctx.waitUntil((async () => {
    let spent = false;
    try {
      const left = await spend(mine, device, FOUR(env)); spent = true;
      const old = !r.own && await env.DB.prepare('UPDATE answers SET hits=hits+1 WHERE id=?1 AND made>?2 RETURNING body').bind(id, now() - 120 * DAY).first();
      if (old) { await say({ t: 'answer', cached: true, left, ...JSON.parse(old.body) }); return; }
      const house = await room(env); if (!house && !mine.GEMINI_KEY && !mine.GROQ_KEY) throw fail('spent', 429);
      const usage = { tokens: 0, models: [] };
      const { cost, ...a } = await answer(house ? mine : { ...mine, AI: null, DB: env.DB }, r, say, usage)
        .finally(() => burn(env, usage.house));
      if (env.TRACE) console.log(JSON.stringify({ ...cost, raw: undefined }));
      await say({ t: 'answer', left, ...a });
      if (!a.none && !r.own) await keep(env, id, r, a).catch(() => {});
    } catch (e) {
      if (env.TRACE) console.log(e.stack || e);
      if (spent) await refund(env, device).catch(() => {});
      await say({ t: 'error', code: e.code || (/^shamela/.test(e.message) ? 'books' : /^think/.test(e.message) ? 'busy' : 'broken') });
    } finally { await w.close().catch(() => {}); }
  })());
  return new Response(readable, { headers: { 'content-type': 'text/event-stream; charset=utf-8', 'cache-control': 'no-store', 'X-Waqti-Version': RELEASE, 'x-accel-buffering': 'no' } });
}

// at night what is left of the free allowance rewrites the most asked answers with the strongest model
export async function polish(env, count = 2) {
  const day = new Date(Date.now() - 7 * DAY * 1000).toISOString().slice(0, 10);
  await env.DB.batch([env.DB.prepare('DELETE FROM uses WHERE day<?').bind(day), env.DB.prepare('DELETE FROM answers WHERE made<?').bind(now() - 150 * DAY)]);
  if (!env.GEMINI_KEY || env.POLISH !== '1') return 0;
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
