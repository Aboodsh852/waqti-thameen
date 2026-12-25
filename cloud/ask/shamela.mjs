// The Shamela library's own public research service (https://mcp.shamela.ws).
import { BOOKS } from './books.mjs';
const HOST = 'https://mcp.shamela.ws';

export async function call(name, args, { tries = 3, wait = 9000, spare = false } = {}) {
  let last = 'empty';
  for (let k = 0; k < tries; k++) {
    if (k) await new Promise(r => setTimeout(r, 500 * k));
    const stop = new AbortController(), timer = setTimeout(() => stop.abort(), wait);
    try {
      const r = await fetch(HOST, { method: 'POST', signal: stop.signal, headers: { 'content-type': 'application/json', accept: 'application/json, text/event-stream', 'user-agent': 'WaqtiThameen/2.0' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name, arguments: args } }) });
      if (r.status === 429) { last = 'busy'; continue; }
      let t = await r.text();
      if (!t.trim()) continue;
      if (/^(event|data):/m.test(t)) t = t.split('\n').filter(l => l.startsWith('data:')).map(l => l.slice(5)).pop();
      const d = JSON.parse(t);
      if (d.error) { last = d.error.message || 'error'; if (/param|valid/i.test(last)) break; continue; }
      const out = d.result.structuredContent || JSON.parse(d.result.content[0].text);
      // when its searchers are busy it says how long to wait, and we wait that long
      if (out.ok === false && out.error === 'busy') { last = 'busy'; if (spare?.done || k + 1 === tries) break; const rest = Math.min(out.details?.retry_after_seconds || 3, 6) * 1000; for (let t = 0; t < rest && !spare?.done; t += 250) await new Promise(r => setTimeout(r, 250)); if (spare?.done) break; continue; }
      if (d.result.isError) { last = JSON.stringify(out).slice(0, 300); break; }
      return out;
    } catch (e) { last = String(e.message || e); } finally { clearTimeout(timer); }
  }
  throw new Error('shamela: ' + last);
}

// The library turns away a burst and asks for five seconds. Ask several things, take what arrives,
// and once enough is on the table give the others only a short grace.
// The library's own site answers a search in a sixth of a second and opens a page in a twentieth, shelf by shelf.
// It ranks by words alone, so many short errands are sent and the pages themselves are weighed afterwards.
const SITE = 'https://shamela.ws/ajax/', HEAD = { 'user-agent': 'WaqtiThameen/3.0', 'x-requested-with': 'XMLHttpRequest' };
const ENT = { amp: '&', lt: '<', gt: '>', quot: '"', nbsp: ' ', '#39': "'" };
const strip = h => (h || '').replace(/<(script|style)[\s\S]*?<\/\1>/g, '').replace(/<a [^>]*btn_tag[\s\S]*?<\/a>/g, '').replace(/<\/p>|<br\s*\/?>/g, '\n').replace(/<[^>]+>/g, '').replace(/&(#?\w+);/g, (m, k) => ENT[k] ?? ' ').replace(/[ \t]+/g, ' ').replace(/ ?\n[ \n]*/g, '\n').trim();
const place = t => { const m = /(?:ج\s*([^،]+)،\s*)?ص\s*(\S+)/.exec(t.replace(/[()]/g, '')), ar = x => x.trim().replace(/\d/g, d => '٠١٢٣٤٥٦٧٨٩'[d]); return m ? (m[1] ? ar(m[1]) + '/ ' + ar(m[2]) : 'ص ' + ar(m[2])) : ''; };
export async function site(term, { cats = [], books = [] } = {}) {
  const body = 'term=' + encodeURIComponent(term) + cats.map(c => '&aqsam%5B%5D=' + c).join('') + books.map(b => '&books%5B%5D=' + b).join('');
  const r = await fetch(SITE + 'search', { method: 'POST', signal: AbortSignal.timeout(4000), headers: { ...HEAD, 'content-type': 'application/x-www-form-urlencoded' }, body });
  if (!r.ok) throw new Error('shamela: site ' + r.status);
  return (await r.text()).split('<article class="srch-result">').slice(1).map(a => {
    const ref = /\/book\/(\d+)\/(\d+)/.exec(a), of = c => strip((new RegExp(c + '">([\\s\\S]*?)</span>').exec(a) || [])[1]);
    if (!ref) return null;
    const b = +ref[1], k = BOOKS.get(b);
    return { b, p: +ref[2], title: of('text-primaryy'), author: of('text-gray').replace(/^\[|\]$/g, ''), at: place(of('srch-page-ref')), text: strip((/srch-snippet-text">([\s\S]*?)(?:<\/span> <button|<\/p>)/.exec(a) || [])[1]), main: true, brief: true, cat: k?.cat || 0, died: k?.died || 0 };
  }).filter(x => x && x.text);
}
const leaf = async (b, p) => { const r = await fetch(`${SITE}pageContent/${b}/${p}`, { signal: AbortSignal.timeout(1800), headers: HEAD, cf: { cacheEverything: true, cacheTtl: 2592000 } }); if (!r.ok) throw new Error('shamela: leaf ' + r.status); return r.json(); };
// the whole page in place of its snippet, running over to the next when the sentence does
export async function fill(pages) {
  await Promise.all(pages.map(async s => {
    const d = await leaf(s.b, s.p).catch(() => null); if (!d?.nass) return;
    // the editor's footnotes are not the author's words
    let text = strip(d.nass.replace(/<p class="hamesh">[\s\S]*$/, '')); if (text.length < 20) return;
    s.head = typeof d.title === 'string' ? strip(d.title).slice(0, 120) : '';
    if (!s.at && d.pageNum) s.at = place(`${d.part ? 'ج ' + d.part + '، ' : ''}ص ${d.pageNum}`);
    // a chapter found on the map starts here and runs on
    if (d.nextId && (s.chapter || !/[.!؟»﴾)\]]\s*$/.test(text))) { const n = await leaf(s.b, d.nextId).catch(() => null); if (n?.nass) text += ' ' + strip(n.nass.replace(/<p class="hamesh">[\s\S]*$/, '')).slice(0, s.chapter ? 2200 : 700); }
    if (s.chapter) { const i = text.indexOf(s.chapter.slice(0, 40)); if (i > 0) text = text.slice(i); s.head = s.chapter; }
    s.text = text; s.brief = false; s.whole = true;
  }));
  return pages;
}
// Two searches at a time is what it takes without a refusal, so a question keeps to two lanes.
export function lanes(n = 2) {
  let busy = 0; const line = [];
  const next = () => { busy--; line.shift()?.(); };
  return async job => { if (busy >= n) await new Promise(go => line.push(go)); busy++; try { return await job(); } finally { next(); } };
}
export async function soon(jobs, enough, grace = 1500) {
  const spare = { done: false }, got = new Array(jobs.length).fill(null); let left = jobs.length, error = null;
  await new Promise(done => {
    let timer = null; const end = () => { spare.done = true; clearTimeout(timer); done(); };
    if (!left) return done();
    jobs.forEach((job, i) => job(spare).then(v => { got[i] = v; if (!timer && enough(got.filter(Boolean))) timer = setTimeout(end, grace); }, e => { error = e; }).finally(() => { if (!--left) end(); }));
  });
  const fine = got.filter(Boolean); if (!fine.length && error) throw error;
  return fine;
}

const label = md => { const m = /^\[(.*)\]\((.*)\)$/s.exec(md || ''); const t = m ? m[1] : ''; const p = /^(.*)\s*\(([^()]*)\)\s*$/s.exec(t); return { title: (p ? p[1] : t).replace(/\\/g, '').trim(), at: p ? p[2].trim() : '', url: m ? m[2] : '' }; };

// opened pages with their book, author and printed page
export function gather(found) {
  const who = new Map(), main = new Map(), rows = [];
  const layers = [...(found.layers || []), ...(found.results ? [{ key: 'main', results: found.results }] : [])];
  for (const layer of layers) for (const r of layer.results || []) { who.set(r.book_id, r); main.set(r.book_id, layer.key !== 'secondary'); rows.push({ b: r.book_id, title: r.title, author: r.author || '' }); }
  const seen = new Map();
  for (const s of found.evidence?.sources || []) {
    const id = s.book_id + '/' + s.page_id, l = label(s.citation?.markdown), r = who.get(s.book_id);
    if (seen.has(id)) { const o = seen.get(id); if (!o.text.includes(s.text)) o.text = s.offset < o.offset ? s.text + ' ' + o.text : o.text + ' ' + s.text; continue; }
    seen.set(id, { b: s.book_id, p: s.page_id, offset: s.offset || 0, title: l.title || r?.title || '', author: r?.author || '', at: l.at, text: s.text, main: main.get(s.book_id) ?? true, next: s.navigation?.next_page_id, prev: s.navigation?.previous_page_id });
  }
  // the books that were listed but not opened still show a verbatim passage
  for (const layer of layers) for (const r of layer.results || []) {
    const id = r.book_id + '/' + r.page_id;
    if (!r.preview || seen.has(id)) continue;
    const l = label(r.citation?.markdown);
    seen.set(id, { b: r.book_id, p: r.page_id, title: l.title || r.title, author: r.author || '', at: l.at, text: r.preview.replace(/^…|…$/g, '').trim(), main: layer.key !== 'secondary', brief: true });
  }
  for (const p of seen.values()) { const k = BOOKS.get(p.b); p.cat = k?.cat || 0; p.died = k?.died || 0; }
  return { pages: [...seen.values()], books: rows };
}

// The search shows a page through a keyhole, often shut just before the ruling. Open the chosen pages and
// let each window run on, over to the next page if need be. Nothing is lost when the library is slow.
export async function widen(picks, before = 160, after = 760) {
  const want = [...new Map(picks.filter(w => !w.src.whole).map(w => [w.src.b + '/' + w.src.p, { book_id: w.src.b, page_id: w.src.p, max_chars: 5000 }])).values()].slice(0, 8);
  if (!want.length) return picks;
  const d = await call('shamela_open_many', { pages: want, context: 1, max_total_chars: 60000 }, { tries: 1, wait: 2200 }).catch(() => null);
  const all = d && (d.sources || d.pages || d.evidence?.sources) || [], at = (b, p) => all.find(x => x.book_id === b && x.page_id === p);
  for (const w of picks) {
    const s = at(w.src.b, w.src.p), text = s?.text?.trim(); if (!text) continue;
    const key = w.text.trim().split('\n').sort((a, b) => b.length - a.length)[0].slice(0, 60), i = text.indexOf(key); if (i < 0) continue;
    const next = at(w.src.b, s.navigation?.next_page_id)?.text?.trim(), full = next && text.length - i < after ? text + ' ' + next.slice(0, after) : text;
    let a = Math.max(0, i - before), z = Math.min(full.length, i + Math.max(after, w.text.length));
    if (a) { const k = full.slice(a, i).search(/[.؟!؛\n]\s/); a = k >= 0 ? a + k + 1 : i; }
    if (z < full.length) { const k = Math.max(...['.', '؟', '!', '؛', '\n'].map(c => full.lastIndexOf(c, z))); if (k > i + 200) z = k + 1; }
    const long = full.slice(a, z).trim(); if (long.length > w.text.length) w.text = long;
  }
  return picks;
}

// a page with the end of the sentence before it and the sentence that runs over to the next page
export async function open(b, p) {
  const d = await call('shamela_open_many', { pages: [{ book_id: b, page_id: p, max_chars: 9000 }], context: 1, max_total_chars: 24000 });
  const all = d.sources || d.pages || d.evidence?.sources || [], at = k => all.find(x => x.page_id === k), s = at(p);
  if (!s) throw new Error('shamela: page');
  const l = label(s.citation?.markdown), prev = s.navigation?.previous_page_id, next = s.navigation?.next_page_id, done = /[.!؟»﴾)\]]\s*$/;
  let text = (s.text || '').trim();
  const after = at(next)?.text?.trim(), before = at(prev)?.text?.trim();
  if (after && text && !done.test(text)) { const m = /^[\s\S]{0,420}?[.!؟]/.exec(after); text += ' ' + (m ? m[0] : after.slice(0, 300)); }
  if (before && !done.test(before)) { const i = Math.max(before.lastIndexOf('. '), before.lastIndexOf('؟ '), before.lastIndexOf('\n')); if (i > 0 && before.length - i < 420) text = before.slice(i + 1).trim() + ' ' + text; }
  const k = BOOKS.get(b);
  return { b, p, title: l.title, at: l.at, author: '', text, main: true, here: true, cat: k?.cat || 0, died: k?.died || 0 };
}

// Whose words are these? Old books open with an introduction by their modern editor, and nothing in the page says so.
// Two things give it away: the heading it stands under, and words no old author used. Measured on 74 editors' pages
// and 144 old ones: two such words in one page are an editor in all cases but one.
const bare = t => t.replace(/[\u064B-\u0652\u0670\u0640]/g, '').replace(/[أإآ]/g, 'ا').replace(/ة/g, 'ه');
const EDITOR = /(مقدمه|كلمه|تمهيد|تقديم|تصدير|قسم)\s+(ال)?(تحقيق|محقق|طبع|ناشر|معتني|دراسه|مراجع)|(ترجمه|حياه|سيره|منهج|نبذه عن|عن|عصر|التعريف ب)\s*(ال|لل)?(مؤلف|مصنف|شارح|ناظم|محقق|تحقيق|كتاب)|(النسخ|الاصول) (الخطي|المخطوط|المعتمد)|وصف (ال)?(نسخ|مخطوط)|دراسه (ال)?(كتاب|مؤلف)|(عنوان|اسم|نسبه|توثيق) الكتاب|(المبحث|المطلب)\s.*(اسمه|نسبه|مولده|نشاته|شيوخه|تلاميذه|تلامذته|وفاته|مؤلفاته|مصنفاته|اثاره|مكانته|ثناء العلماء|رحلاته|عقيدته|مذهبه|عصره|طلبه للعلم)|^[\s\d٠-٩.*:\-–()]*(اسمه ونسبه|نشاته|عصره|حياته العلميه|مكانته العلميه|اثاره العلميه|اهم كتبه|ومن اهم كتبه|مؤلفاته)/;
const MODERN = ['حضار', 'ثقاف', 'الفكري', 'السياسيه|السياسي ', 'الاجتماعي', 'الاقتصادي', 'العصر (العباسي|الاموي|الذهبي|الحديث|المملوكي|الجاهلي)', 'شخصيت', 'النشاط|نشاطه العلمي', 'مخطوط', 'طبعه |مطبوع|مطبعه', 'الهجري|الميلادي', 'الدراسات|دراسه ', 'الباحث', 'استغلال', 'مؤلفات', 'نشاته|نشا في|بيئت', 'الحركه (ال)?(علمي|فكري)', 'ازدهر|ازدهار|النهضه', 'الاتجاه|التيار', 'الدكتور|دكتوراه|ماجستير|المستشرق', 'انتاج|النتاج', 'بشكل |بصوره |من الناحيه', 'اسلوبه', 'الدوله (العباسي|الاموي|العثماني|المملوكي)', '(مكانته|المكانه|منزلته|الحياه|الحاله) (العلمي|السياسي)', 'العالم الاسلامي|التاريخ الاسلامي|الفكر الاسلامي', 'موسوع', 'نسخه خطي|النسخه الخطي|المحقق(ين)? ', 'المصدر السابق|المرجع السابق', 'رحلاته', 'موضوعات', 'تطور', 'المجتمع', 'من خلال'].map(x => new RegExp(x));
const marks = t => MODERN.reduce((n, m) => n + m.test(t), 0);
export function kindOf(head, text = '', died = 0) {
  const h = bare(head || '');
  if (/^[\s\d٠-٩.\-–()\[\]]*(ال)?(فهرس|فهارس|محتويات|ثبت المصادر|مصادر والمراجع)/.test(h)) return 'index';
  if (EDITOR.test(h)) return 'editor';
  if (!(died > 0 && died < 1250)) return '';
  const soft = /^[\s\d٠-٩.*:\-–()\[\]]*(ال)?(تمهيد|مقدمه|افتتاحيه|تقديم|تصدير|مبحث|مطلب)/.test(h) && !/(مؤلف|مصنف)/.test(h);
  return marks(h + ' ') + marks(bare(text)) + soft >= 2 ? 'editor' : '';
}
export async function chapter(b, p) {
  const r = await fetch(`https://shamela.ws/ajax/pageContent/${b}/${p}`, { signal: AbortSignal.timeout(3000), headers: { 'user-agent': 'WaqtiThameen/2.0', 'x-requested-with': 'XMLHttpRequest' }, cf: { cacheEverything: true, cacheTtl: 2592000 } });
  const t = r.ok ? (await r.json()).title : '';
  return typeof t === 'string' ? t.replace(/<[^>]*>/g, '').replace(/\s+/g, ' ').trim().slice(0, 120) : '';
}
