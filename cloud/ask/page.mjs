// The helpers for an open page: its hard words, its hadiths, the men it names, what other books say of its matter, the explanation of it in the
// commentaries, and its own sentences that carry it. All of it is copied from books; a model only points at lines or says which passage speaks of the same matter.
import { words } from './shelf.mjs';
import { LINES, ROOMS, SHELF, chapter, clean, flat, library, nearest, numbers, placed, sentences, study } from './study.mjs';
import { commentary, desk, facts, said, source, word } from './facts.mjs';
import { DICT, fit, hard } from './lexicon.mjs';
import { tokens } from './sayings.mjs';
import { cite as citeMan, life, nk } from './people.mjs';
import { answer as aboutVerse, flat as bare, neat } from './quran.mjs';

const ar = n => String(n).replace(/\d/g, d => '٠١٢٣٤٥٦٧٨٩'[d]), many = (n, [one, two, few, lots]) => n === 1 ? one : n === 2 ? two : `${ar(n)} ${n < 11 ? few : lots}`;
const base = (B, kind) => ({ kind, level: 'sure', free: true, from: null, points: [], stats: { books: B.count || 0, of: { books: B.count || 0 } } });
const vol = at => ({ vol: at?.split('/')[0], page: at?.split('/')[1] });

/** معاني الكلمات */
export function selectedContext(text, pick) {
  const strip = s => s.replace(/[\u064b-\u065f\u0670ـ]/g, '');
  const target = pick.trim();
  const hits = [...text.matchAll(/[ء-ي\u064b-\u065f\u0670ـ]+/g)].filter(m => strip(m[0]) === strip(target));
  const exact = hits.filter(m => m[0] === target);
  const match = exact.length === 1 ? exact[0] : hits.length === 1 ? hits[0] : null;
  if (!match) return { word: target, around: '' };
  const word = strip(target) === target ? match[0] : target;
  return { word, around: text.slice(Math.max(0, match.index - 90), match.index + match[0].length + 90) };
}

export async function hardWords(env, here, pick, decide) {
  const { f: F, b: B } = library(env), { X } = desk(env);
  if (pick && tokens(pick).length === 1) {
    const selected = selectedContext(here.text, pick);
    const a = await word(env, selected.word, { ...selected, told: true, n: 1 }, decide);
    if (a) return a;
  }
  const L = await fit(await hard(F, X, pick || here.text, { max: 7 }), decide); if (!L.length) return null;
  return { ...base(B, 'words'), lead: '', points: L.slice(0, 7).map(w => ({ text: w.word.replace(/[\u064b-\u0650\u0652]+$/, ''), kind: 'word', cites: [{ b: w.b, p: w.p, title: DICT[w.b][0], author: DICT[w.b][1], at: placed(vol(w.at)), of: 'book', quote: w.text, here: false }] })) };
}

const LINK = new Set(['حدثنا', 'حدثني', 'اخبرنا', 'اخبرني', 'انبانا', 'ثنا', 'نا', 'انا', 'عن', 'سمعت', 'سمع']), SPOKE = new Set(['قال', 'قالت', 'يقول', 'تقول']);
/** what is told, without the chain of those who told it: the words stay as they are, and a mark stands where the chain was */
export function matn(text) {
  const t = text.split(/\s+/).filter(Boolean), f = t.map(bare), first = f.slice(0, 5).findIndex(w => LINK.has(w) && w !== 'عن' && w !== 'سمع'); if (first < 0) return text;
  let last = first, named = false; for (let i = first; i < t.length && i - last < 15; i++) { if (/^(النبي|رسول)$/.test(f[i])) { named = true; break; } if (LINK.has(f[i])) last = i; }
  let from = last + 1; if (!named) { const j = f.slice(last + 1, last + 13).findIndex(w => SPOKE.has(w)); if (j < 0) return text; from = last + 2 + j; } return t.length - from < 5 ? text : '… ' + t.slice(from).join(' ');
}
/** the hadiths that stand on a page: quoted words after the Prophet is named, or after a chain of narrators */
export function hadithsIn(text, M) {
  const out = [], seen = new Set(), t = text.replace(/\n/g, ' '); const add = s => { s = neat(s).replace(/^[\s:،."«]+|[\s:،."»]+$/g, ''); const T = tokens(s), k = T.slice(0, 6).join(' '); if (T.length < 4 || T.length > 110 || seen.has(k) || M?.find(s)?.exact) return; seen.add(k); out.push(s); };
  for (const m of t.matchAll(/(?:ﷺ|صلى الله عليه وسلم|﵌|عليه السلام|عليه الصلاة والسلام|مرفوعا|حديث|لقوله|قال|يقول|رسول الله|النبي)[^«"“]{0,60}[«"“]([^»"”]{14,900})[»"”]/g)) add(m[1]); if (!out.length) for (const m of t.matchAll(/(?:قال|يقول|أن)\s+(?:رسول الله|النبي)\s*(?:ﷺ|صلى الله عليه وسلم)\s*(?:قال|يقول)?\s*:?\s*([^.»"]{20,260})[.»"]/g)) add(m[1]); return out;
}
/** خرّج الأحاديث */
export async function hadiths(env, here, pick) {
  const { b: B } = library(env), { M } = desk(env); await Promise.all([B.open(), M.open()]); const L = pick && tokens(pick).length > 3 ? [pick] : hadithsIn(here.text, M).slice(0, 5); if (!L.length) return null;
  const A = (await Promise.all(L.map(text => said(env, { ask: 'grade', text: brief(text, 24), who: '' }).then(a => [text, a]).catch(() => null)))).filter(x => x && x[1].verdict !== undefined || x?.[1].level === 'open'); if (!A.length) return null; if (L.length === 1) return { ...A[0][1], saying: A[0][0] };
  return { ...base(B, 'hadith'), lead: '', points: A.map(([text, a]) => ({ text: head(text, 9), kind: 'hadith', note: a.lead, verdict: a.verdict || '', cites: [a.from, ...a.points.map(p => p.cites[0])].filter((c, i, all) => c && all.findIndex(o => o && o.b === c.b && o.p === c.p && o.at === c.at) === i).slice(0, 2) })) };
}
/** a long hadith is known by its beginning */
const brief = (t, n) => { const w = t.trim().split(/\s+/); return w.length <= n + 6 ? t : w.slice(0, n).join(' '); };
const head = (t, n) => { const w = t.replace(/\s+/g, ' ').split(' '); return w.length <= n ? w.join(' ') : w.slice(0, n).join(' ') + ' …'; };

/** the names of men on a page, as they are written there */
export function namesIn(text) {
  const t = neat(text), out = new Map(), W = [...t.matchAll(/[\u0621-\u064a\u064b-\u065f\u0670]+|[،,.؛:()«»"[\]﴿﴾]/g)].map(m => ({ w: m[0], f: nk(m[0]), at: m.index })), stop = /^(قال|قالت|وقال|عن|ان|انه|في|من|الي|علي|هو|هذا|كان|وكان|حدثنا|اخبرنا|اخبرني|حدثني|رضي|رحمه|الله|ﷺ|الذي|التي|و|ثم|لم|لا|ما|قد|سمعت|سمع|يقول|روي|رواه|ذكر|عند|بين|كتاب|باب|فقال|قلت|له|لي|به|يوم|سنه|وعن|ومن|وهو|وقد)$/, given = /^(محمد|احمد|علي|عمر|عثمان|حسن|الحسن|الحسين|حسين|عبد|ابراهيم|اسماعيل|يحيي|سعيد|سعد|سفيان|مالك|انس|خالد|زيد|جابر|يوسف|موسي|عيسي|داود|سليمان|حماد|وكيع|هشام|معاويه|جعفر|طلحه|الزبير|حذيفه|معاذ|بلال|عمار|عائشه|عايشه|فاطمه|خديجه|حفصه|اسماء|زينب|عامر|عطاء|مجاهد|قتاده|طاووس|عكرمه|نافع|شعبه|ايوب|بشر|بكر|حمزه|العباس|الفضل|القاسم|سالم|عروه|عبيد|مسلم|الليث|الربيع|يزيد|يونس|اسحاق|ثابت|حميد|سعيد|صالح|طارق|عدي|عمران|عمرو|كعب|لبيد|مصعب|منصور|نصر|هارون|هند|واثله|وهب)$/;
  for (let i = 0; i < W.length; i++) { const x = W[i], f = x.f.replace(/^(و|ف|ل|ب|ك)(?=(ابن|ابو|ابي|ام|ال|عبد|محمد|احمد|عمر))/, ''); if (!f) continue; let j = i, L = [f]; const kunya = /^(ابن|ابو|ابي|ابا|ام)$/.test(f), next = W[i + 1]?.f; if (!(kunya && next && !stop.test(next) || (given.test(f) || /^ال.{3,}$/.test(f)) && next === 'بن' || f === 'عبد' && W[i + 2]?.f === 'بن')) continue;
    if (kunya || f === 'عبد') { j++; L.push(W[j].f); if (/^(عبد)$/.test(W[j].f) && W[j + 1]?.f) { j++; L.push(W[j].f); } } while (L.length < 9) { const a = W[j + 1]?.f, b = W[j + 2]?.f; if (a === 'بن' || a === 'ابن' || a === 'بنت') { if (!b || stop.test(b) && b !== 'علي') break; L.push(a === 'ابن' ? 'بن' : a, b); j += 2; if (/^(عبد|ابي|ابو)$/.test(b) && W[j + 1]?.f) { j++; L.push(W[j].f); } } else if (a && /^ال.{3,}(ي|يه|ه)?$/.test(a) && !stop.test(a) && W[j + 1].at - (W[j].at + W[j].w.length) < 3) { L.push(a); j++; break; } else break; } if (L.length < 2) continue; const name = L.join(' '); if (!out.has(name)) out.set(name, { name, at: x.at, n: L.length }); i = j; }
  // a man known by one name, after words that lead to a man
  for (const m of t.matchAll(/(?:الإمام|الشيخ|الحافظ|العلامة|القاضي|الإمامُ|قال|وقال|عند|مذهب|ذكره?|رواه|أخرجه|صححه|قول|وقول|لقول)\s+(ال[\u0621-\u064a\u064b-\u065f]{4,14}ي[ّ\u064b-\u0652]*)(?=[\s،.:)])/g)) { const k = nk(m[1]); if (!out.has(k) && ![...out.keys()].some(o => o.endsWith(' ' + k))) out.set(k, { name: k, at: m.index, n: 1 }); } return [...out.values()].sort((a, b) => a.at - b.at);
}
/** من الأعلام هنا؟ */
export async function people(env, here, pick) {
  const { b: B } = library(env), { P } = desk(env); await Promise.all([B.open(), P.open()]); const names = namesIn(pick || here.text).slice(0, 26), got = await Promise.all(names.map(async x => { const L = await P.find(x.name, { most: 4, strict: true }).catch(() => []), a = L[0], b = L[1]; const known = a && (L.some(o => o !== a && o.b !== a.b && o.score > a.score - 2.2) || a.len > 1500); return a && a.score > (x.n < 2 ? 6.4 : 4.9) && !a.kin && (x.n > 2 || known) ? { x, a, sure: a.score - (b?.score || 0) > .4 || x.n > 3 } : null; })), seen = new Set(), out = [];
  for (const g of got.filter(Boolean)) { const k = g.a.i; if (seen.has(k)) continue; seen.add(k); out.push(g); } if (!out.length) return null; const top = out.sort((p, q) => q.a.score - p.a.score).slice(0, 7).sort((p, q) => p.x.at - q.x.at), L = await Promise.all(top.map(g => life(B, g.a, 380)));
  return { ...base(B, 'people'), lead: '', points: L.map(e => ({ text: e.short.split(' ').slice(0, 7).join(' '), kind: 'person', cites: [citeMan(e)] })), note: 'عرفناهم من أسمائهم في الصفحة. وقد يشترك رجلان في الاسم، فراجع السياق.' };
}

// ---------------------------------------------------------------- the page's own lines
const lines = (text, max = 5200) => { const S = sentences(text.replace(/\s*[([]\s*¬[^)\]]{0,6}[)\]]/g, ''), max); return S; }, sheet = S => S.map((s, i) => `${i + 1}. ${s}`).join('\n');
export const GIST = `أمامك صفحة من كتاب جملها مرقمة. لا تكتب كلامًا من عندك، بل دل على أرقام الجمل. اكتب سطرين فقط:
العمود: رقم الجملة الواحدة التي تجمع فكرة الصفحة الكبرى، أو رقمان متتاليان.
المهم: أرقام من ثلاث إلى خمس جمل أخرى، فيها أهم ما في الصفحة من فكرة ودليل ونتيجة، بترتيبها. اترك الأسانيد والمكرر والإحالات.`;
/** لخّص الصفحة: its own sentences that carry it */
export async function gist(env, here, pick, ask) {
  const { b: B } = library(env), S = lines(pick && tokens(pick).length > 30 ? pick : here.text); if (S.length < 4) return null; const v = await ask('quick', GIST, sheet(S), 40, 'gist'), row = k => numbers((new RegExp(k + '\\s*[:：]\\s*(.*)').exec(v) || [])[1] || '').filter(n => S[n - 1]), main = row('العمود').slice(0, 2), more = row('المهم').filter(n => !main.includes(n)).slice(0, 6).sort((a, b) => a - b); if (!main.length && !more.length) return null;
  const c = ids => ({ b: here.b, p: here.p, title: here.title, author: here.author, at: here.at, of: 'book', quote: ids.map((n, k) => (k && n !== ids[k - 1] + 1 ? '… ' : '') + S[n - 1]).join(' '), here: true }), from = main.length ? c(main) : c([more.shift()]); return { ...base(B, 'summary'), lead: from.quote, from, points: more.map(n => ({ text: '', kind: 'line', cites: [c([n])] })) };
}

/** اشرح: the commentaries that speak of these very words */
export async function explain(env, here, pick, decide) {
  const { b: B } = library(env), { M, H } = desk(env); await Promise.all([B.open(), M.open()]); const text = pick || '', n = tokens(text).length; if (n > 0 && n < 3) { const a = await hardWords(env, here, pick, decide); if (a) return a; }
  if (n > 2) { const v = M.find(text); if (v?.exact || v?.share > .9 && n > 4) return aboutVerse(M, B, { ask: 'mean', from: v.hits[0].from, to: Math.min(v.hits[0].to, v.hits[0].from + 5) }).then(a => a && { ...a, free: true }); }
  const found = [], seen = new Set([here.b]), hadith = (n > 2 ? [text] : hadithsIn(here.text, M).slice(0, 1)), S = n > 2 ? [text] : hadith.length ? hadith : lines(here.text, 2600).map(s => matn(s).replace(/^… /, '')).filter(s => { const k = tokens(s).length; return k > 6 && k < 60; }).slice(0, 5); for (const h0 of hadith) { const h = brief(h0, 24), e = await H.find(h).catch(() => null); if (e) { const a = await facts(env, `شرح حديث «${h}»`); if (a) return { ...a, saying: h }; } }
  for (const s of S) { const part = tokens(s).length > 18 ? s.split(/\s+/).slice(0, 14).join(' ') : s, L = await commentary(B, part, { most: 4, size: 620, keep: x => !seen.has(x.b) && x.b !== here.b && /شرح|حاشية|تعليق|تحفة|فيض|دليل الفالحين|مرقاة|عون|نيل|سبل|فتح|تفسير|إيضاح|توضيح|بيان|منحة|المفهم|التمهيد|الاستذكار/.test(x.title) }).catch(() => []); for (const x of L) if (!seen.has(x.b)) { seen.add(x.b); found.push({ x, of: s }); } if (found.length > 3) break; }
  if (!found.length) return null; const c = found.map(({ x, of }) => ({ text: n > 2 || new Set(found.map(f => f.of)).size < 2 ? '' : head(of, 10), kind: 'book', cites: [source(x, x.quote)] })); return { ...base(B, 'explain'), lead: c[0].cites[0].quote, about: found[0].of, from: c[0].cites[0], points: c.slice(1, 6) };
}

// ---------------------------------------------------------------- what do other books say of the matter of this page?
export const MATTER = `أمامك صفحة من كتاب جملها مرقمة. حدد مسألتها الكبرى التي يتكلم فيها علماء غير مؤلفها، ولا تكتب فيها رأيا. اكتب سبعة أسطر فقط بلا شرح:
المسألة: سؤال قصير عنها، من أربع إلى عشر كلمات
قول الصفحة: أرقام من جملة إلى ثلاث تصرح بقول المؤلف في هذه المسألة، أو ٠
بحث: مفهومان أو ثلاثة، بين كل مفهوم والذي بعده علامة ؛ وجوبا، وكل مفهوم كلمتان أو ثلاث مترادفة بينها /
بحث: بحث آخر بألفاظ القدماء بالشكل نفسه
بحث: بحث ثالث بالشكل نفسه، أوله لفظ الباب الذي تذكر فيه المسألة
الباب: كلمة واحدة: فقه أو عقيدة أو حديث أو تفسير أو سيرة أو تاريخ أو لغة أو آداب أو عام
مثال لصفحة في غسل الجمعة:
المسألة: ما حكم غسل الجمعة؟
قول الصفحة: 3، 4
بحث: غسل/اغتسال؛ جمعة؛ واجب/سنة/مستحب
بحث: من جاء منكم الجمعة/محتلم؛ فليغتسل/غسل
بحث: كتاب الجمعة/الطهارة؛ غسل الجمعة؛ حكم/وجوب
الباب: فقه`;
const wayIn = x => x.split(/[؛;]/).map(c => [...new Set(c.split('/').map(flat).filter(Boolean))]).filter(c => c.length);
/** قارن بكتب أخرى */
export async function compare(env, here, pick, { ask, decide, embed, say }) {
  const { b: B } = library(env), S = lines(pick && tokens(pick).length > 24 ? pick : here.text, 4200); if (!S.length) return null; await B.open(); const v = await ask('quick', MATTER, (pick ? `العبارة التي حددها القارئ: ${pick}\n\n` : '') + `كتاب: ${here.title}\n${sheet(S)}`, 230, 'matter'), row = k => (new RegExp(k + '\\s*[:：]\\s*(.*)').exec(v) || [])[1] || '';
  const issue = flat(row('المسألة')), own = numbers(row('قول الصفحة')).filter(n => S[n - 1]).slice(0, 3).sort((a, b) => a - b), ways = [...v.matchAll(/بحث\s*[:：]\s*(.+)/g)].map(m => wayIn(m[1])).filter(w => w.length > 1).slice(0, 3), field = Object.keys(ROOMS).find(k => row('الباب').includes(k)) || 'عام', rooms = ROOMS[field]; if (!issue || !ways.length) return null;
  say?.({ t: 'stage', s: 'search', phrases: [issue] }); const said_ = matn(own.map((n, k) => (k && n !== own[k - 1] + 1 ? '… ' : '') + S[n - 1]).join(' ')), mine = clean(here.title).slice(0, 18), found = await B.look(ways, s => rooms[s] ? 8 : 3), P = (await B.read([...found.values()].flat().map(x => x[0]))).filter(x => x.b !== here.b && clean(B.names[x.b]?.[0] || '').slice(0, 18) !== mine);
  const ranked = await nearest(embed, [issue, said_.slice(0, 300) || issue], P, b => B.names[b]?.[0] || ''), used = new Map(), shelf = new Map(), L = []; for (const x of ranked) { if (L.length >= 14 || x.near < ranked[0].near - .16) break; if (used.get(x.b) || (shelf.get(x.s) || 0) >= (rooms[x.s] ? 3 : 2)) continue; used.set(x.b, 1); shelf.set(x.s, (shelf.get(x.s) || 0) + 1); L.push(x); } if (!L.length) return null;
  say?.({ t: 'stage', s: 'read', pages: P.length, books: B.count, list: L.slice(0, 10).map(x => ({ b: x.b, p: x.p, title: clean(B.names[x.b][0]), author: B.names[x.b][1] })) });
  const Q = {}; L.forEach((x, i) => { Q['s' + (i + 1)] = { type: 'noul', instructions: `هل يتكلم النص ${i + 1} في هذه المسألة نفسها، لا في مسألة تشبهها؟` }; if (said_) Q['d' + (i + 1)] = { type: 'noul', instructions: `هل يصرح النص ${i + 1} بقول في هذه المسألة يخالف قول الصفحة؟` }; });
  const a = await decide(`المسألة: ${issue}\nقول الصفحة: ${said_.slice(0, 600) || 'لم تصرح بقول'}\n\n${L.map((x, i) => `${i + 1}) من ${clean(B.names[x.b][0]).slice(0, 50)}: ${x.text.replace(/\s+/g, ' ').slice(0, 420)}`).join('\n')}`, Q), T = L.map((x, i) => ({ x, same: a['s' + (i + 1)]?.noul ?? 0, against: a['d' + (i + 1)]?.noul ?? 0 })).filter(t => t.same >= .5).sort((p, q) => q.same + q.against * .3 - p.same - p.against * .3).slice(0, 8); if (!T.length) return { ...base(B, 'compare'), free: false, level: 'near', issue, lead: '', note: 'لم نجد في الكتب الأخرى كلامًا في هذه المسألة بعينها.', points: [] };
  say?.({ t: 'stage', s: 'check' }); const N = [], sheet_ = T.map((t, i) => { const from = N.length, G = sentences([t.x.text, t.x.after?.text || ''].join(' ').replace(/\s*[([]\s*¬[^)\]]{0,6}[)\]]/g, ''), 620); G.forEach(s => N.push({ s, i })); return `\nنص ${i + 1}، من ${clean(B.names[t.x.b][0]).slice(0, 50)}:\n${G.map((s, k) => `${from + k + 1}. ${s}`).join('\n')}`; }).join('\n'), w = await ask('quick', LINES, `السؤال: ${issue}\nالمسألة: ${issue}\n${sheet_}`, 110, 'lines').catch(() => '');
  const points = T.map((t, i) => { let ids = numbers((new RegExp(`نص\\s*(?:${i + 1}|${ar(i + 1)})\\s*[:：]\\s*(.*)`).exec(w) || [])[1] || '').filter(n => N[n - 1]?.i === i).slice(0, 3); if (!ids.length) ids = N.map((n, k) => n.i === i ? k + 1 : 0).filter(Boolean).slice(0, 2); const quote = matn(ids.map(n => N[n - 1].s).join(' ')); return { text: SHELF[t.x.s], kind: t.against >= .55 ? 'against' : 'with', cites: [{ ...source({ ...t.x, ...B.about(t.x.b) }, quote) }] }; }), no = points.filter(p => p.kind === 'against').length, yes = points.length - no;
  const books = n => n === 1 ? 'كتاب واحد' : n === 2 ? 'كتابان' : `${ar(n)} كتب`, note = !said_ ? `${books(points.length)} من كتب أخرى في هذه المسألة.` : no && yes ? `${books(yes)} على ما في الصفحة، و${books(no)} على خلافه.` : no ? `ما وجدناه في الكتب الأخرى (${ar(no)}) يخالف ما في الصفحة.` : `ما وجدناه في الكتب الأخرى (${ar(yes)}) على ما في الصفحة أو يزيده بيانًا.`;
  return { ...base(B, 'compare'), free: false, issue, lead: note, own: said_ ? { b: here.b, p: here.p, title: here.title, author: here.author, at: here.at || '', of: 'book', quote: said_, here: true } : null, points: points.sort((p, q) => (q.kind === 'against') - (p.kind === 'against')), stats: { pages: P.length, books: B.count, of: { books: B.count } } };
}

// ---------------------------------------------------------------- a question about the page
export const ASKED = `أمامك سؤال قارئ عن صفحة يقرؤها، ثم جمل الصفحة مرقمة. لا تكتب جوابا من عندك. اكتب سطرا واحدا فقط:
الجواب: أرقام من جملة إلى أربع من الصفحة، إذا قرأها القارئ وحدها عرف جواب سؤاله، أو ٠ إن لم يكن جوابه فيها.`;
export async function askPage(env, q, here, pick, kit) {
  const { b: B } = library(env), { ask, decide } = kit, S = lines(here.text, 5200); await B.open(); const near = pick ? `العبارة التي حددها القارئ: ${pick.slice(0, 400)}\n` : '', v = S.length ? await ask('quick', ASKED, `${near}السؤال: ${q.slice(0, 400)}\n\n${sheet(S)}`, 24, 'asked').catch(() => '') : '', ids = numbers((/الجواب\s*[:：]\s*(.*)/.exec(v) || [])[1] || '').filter(n => S[n - 1]).slice(0, 4).sort((a, b) => a - b), c = ids.length ? { b: here.b, p: here.p, title: here.title, author: here.author, at: here.at || '', of: 'book', quote: ids.map((n, k) => (k && n !== ids[k - 1] + 1 ? '… ' : '') + S[n - 1]).join(' '), here: true } : null;
  if (c) { const t = await decide(`سؤال القارئ عن الصفحة:\n${q.slice(0, 400)}\n\nالنص:\n${c.quote.slice(0, 1200)}`, { full: { type: 'noul', instructions: 'هل في ألفاظ هذا النص جواب ما سأل عنه القارئ؟' } }, 'flash').then(a => a.full.noul, () => .6); if (t >= .5) return { ...base(B, 'page'), lead: c.quote, from: c, points: [] }; }
  const a = await study(env, q, { ...kit, before: `يقرأ القارئ صفحة من كتاب «${clean(here.title)}»، فيها: ${(pick || here.text).replace(/\s+/g, ' ').slice(0, 420)}` }); return a.none ? a : { ...a, beyond: 'ليس جوابه في الصفحة، فبحثنا عنه في كتب المكتبة.' };
}
export { chapter, clean, flat, words };
