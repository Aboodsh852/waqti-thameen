// Arabic text helpers: one folding for searching, ranking and checking quotations.
const MARKS = /[ؐ-ؚـً-ٰٟۖ-ۭ​-‏‪-‮⁦-⁩﻿]/g;
const WORD = /[\p{L}\p{N}\p{M}ـ‌-‏]+/gu;

export const foldWord = w => w.replace(MARKS, '').replace(/[أإآٱ]/g, 'ا').replace(/ى/g, 'ي').replace(/ؤ/g, 'و').replace(/ئ/g, 'ي').replace(/ة/g, 'ه').replace(/[‌-‏]/g, '').toLowerCase();

// words with their place in the original text; bare numbers are footnote marks and are skipped
export function words(text) {
  const out = [];
  for (const m of text.matchAll(WORD)) {
    const f = foldWord(m[0]);
    if (!f || /^[\d٠-٩]+$/.test(f)) continue;
    out.push({ f, a: m.index, z: m.index + m[0].length });
  }
  return out;
}
export const fold = text => words(text).map(w => w.f).join(' ');

const STOP = new Set('من في على عن الي ان انه انها هو هي هم ما لا لم لن قد كان كانت ثم او اي كل بعض هذا هذه ذلك تلك الذي التي الذين به له لها فيه فيها عليه عليها منه منها بين عند غير قال قوله وقال فقال كما اذا اذ حتي بل ولا وما وهو وهي فهو يا ايها هل كيف لماذا متي اين ماذا وفي ومن وعلي وقد ولم فلا فان وان لان وكان الله رحمه تعالي صلي وسلم عليه رضي عنه ابن ابو ابي بن'.split(' '));
export function stem(w) {
  let s = w;
  for (const p of ['وبال', 'فبال', 'وال', 'فال', 'بال', 'كال', 'لل', 'ال']) if (s.startsWith(p) && s.length - p.length >= 3) { s = s.slice(p.length); break; }
  if (s === w && s.length >= 5 && /^[وفبلك]/.test(s)) s = s.slice(1);
  for (const x of ['هما', 'تها', 'ها', 'هم', 'هن', 'كم', 'نا', 'ات', 'ون', 'ين', 'ان', 'وا', 'يه', 'ته', 'ه', 'ي']) if (s.endsWith(x) && s.length - x.length >= 3) { s = s.slice(0, -x.length); break; }
  return s;
}
export const keys = text => [...new Set(words(text).map(w => w.f).filter(w => w.length > 1 && !STOP.has(w)).map(stem))];

// Search may ignore numbers. Evidence cannot. Ignore only short, explicitly bracketed footnotes.
const digits = text => text.replace(/[٠-٩]/g, d => String(d.charCodeAt(0) - 1632)).replace(/[۰-۹]/g, d => String(d.charCodeAt(0) - 1776));
function quoteWords(text) {
  const result = [];
  for (const m of text.matchAll(WORD)) {
    const f = digits(foldWord(m[0]));
    const a = m.index, z = a + m[0].length;
    if (!f || (/^\d{1,2}$/.test(f) && (text[a-1] === '(' && text[z] === ')' || text[a-1] === '[' && text[z] === ']'))) continue;
    result.push({ f, a, z });
  }
  return result;
}
const negation = /^(?:[وف]?(?:لا|لن|لم|ليس|ليست|ليسوا|لست|غير|دون|الا|يمنع|يكره|يحرم))$/;
const protectedWord = x => negation.test(x) || /\p{N}/u.test(x) ||
  /^(?:[وف]?(?:واحد|اثنان|اثنين|اثنتان|اثنتين|ثلاث|اربع|خمس|ست|سبع|ثمان|تسع|عشر|عشرون|ثلاثون|ميه|مايه|الف|يجب|يجوز|يباح|يصح|يستحب|يسن|واجب|مكروه|جايز|صحيح|ضعيف|باطل|حرام|حلال)ه?)$/.test(x);
const anchors = a => a.map(w => w.f).filter(protectedWord).join(' ');
const signals = text => anchors(quoteWords(text));

// The same wording can occur in a negative and an affirmative sentence on one page.
// Never start just after an omitted negator, even when the remaining words are exact.
const clippedNegation = (s, i, text) => i > 0 && negation.test(s[i-1].f) && !/[.؛!؟،:\n]/.test(text.slice(s[i-1].z, s[i].a));

// the true wording of a quotation inside its page, or null when the page does not say it
export function locate(page, quote) {
  if (!quote || quote.length > 1200) return null;
  const q = quoteWords(quote), n = q.length;
  if (n < 2 || n > 96) return null;
  const s = page.proofWords ||= quoteWords(page.text);
  const cut = (i, j) => {
    let a = s[i].a, z = s[j].z;
    // a saying cut a few words before its end is allowed to finish
    const on = /^[^.؟!؛:\n»"”)\]]{1,42}(?=[.؟!؛»"”\n]|$)/.exec(page.text.slice(z)); if (on && j - i > 3 && !/^\s*[،]/.test(on[0])) z += on[0].trimEnd().length;
    const tail = /^[)\]»”"'؟!.،؛:﴾]+/.exec(page.text.slice(z)); if (tail) z += tail[0].replace(/[،؛:]+$/, '').length;
    const head = /[(«“"﴿]+$/.exec(page.text.slice(Math.max(0, a - 2), a)); if (head) a -= head[0].length;
    return { text: page.text.slice(a, z).replace(/\s+/g, ' ').trim(), a, z, exact: true };
  };
  for (let i = 0; i + n <= s.length; i++) { let k = 0; while (k < n && s[i + k].f === q[k].f) k++; if (k === n && !clippedNegation(s, i, page.text)) return cut(i, i + n - 1); }
  if (n < 5 || n > 42) return null;
  const required = anchors(q);
  // a slip of one word in ten is mended from the page itself
  let best = null;
  const lim = Math.max(1, Math.floor(n * .12));
  for (let i = 0; i < s.length; i++) {
    if (s[i].f !== q[0].f && s[i].f !== q[1].f || clippedNegation(s, i, page.text)) continue;
    const m = Math.min(s.length - i, n + lim), prev = Array.from({ length: m + 1 }, (_, j) => j);
    let row = prev;
    for (let a = 1; a <= n; a++) { const r = [a]; for (let b = 1; b <= m; b++) r[b] = Math.min(row[b] + 1, r[b - 1] + 1, row[b - 1] + (q[a - 1].f === s[i + b - 1].f ? 0 : 1)); row = r; }
    for (let b = Math.max(1, n - lim); b <= m; b++) if (row[b] <= lim && (!best || row[b] < best.d)
        && anchors(s.slice(i, i + b)) === required) best = { d: row[b], i, j: i + b - 1 };
  }
  return best ? { ...cut(best.i, best.j), exact: best.d === 0 } : null;
}

// Model input only. We never change a source page or append generated text to it.
// Long adjacent OCR repeats are represented once, with their multiplicity. Preserve spelling,
// vowels, all numbers and word order in the identity check; a near match is a different sentence.
export function compactSource(input) {
  const sentences = input.replace(/[^\S\n]+/g, ' ').replace(/ *\n(?: *\n)+ */g, '\n').trim()
    .split(/(?<=[.؟!؛])\s+|\n/u);
  const out = [];
  for (let i = 0; i < sentences.length;) {
    const value = sentences[i].trim();
    let end = i + 1;
    if (value.length >= 82) {
      while (end < sentences.length && sentences[end].trim() === value) end++;
    }
    if (end - i >= 3) out.push(value + ' ⟦تكرّر حرفيًا ×' + (end - i) + '⟧');
    else for (let n = i; n < end; n++) if (value) out.push(value);
    i = end;
  }
  return out.join('\n');
}

// Keep word boundaries and source offsets. Adjacent windows overlap only at the seam.
function windows(src, rank, size, wins) {
  const text = src.text, n = text.length;
  let at = 0;
  while (at < n) {
    while (at < n && /\s/.test(text[at])) at++;
    let end = Math.min(n, at + size);
    if (end < n) {
      const threshold = at + Math.floor(size * .65);
      let k = end;
      while (k > threshold && !/[.؟!؛\n]/.test(text[k - 1])) k--;
      if (k <= threshold) {
        k = end;
        while (k > threshold && !/\s/.test(text[k])) k--;
      }
      if (k > threshold) end = k;
    }
    const part = text.slice(at, end).trimEnd();
    if (part.length > 40) wins.push({ src, rank, at, text: part });
    if (end >= n) break;
    let next = end - Math.min(92, Math.floor(size / 6));
    while (next < end && !/\s/.test(text[next])) next++;
    at = Math.max(at + 1, next);
  }
}

// short readable windows of each page, the ones nearest to the question first
export function passages(sources, question, phrases, { max = 12, size = 760, perPage = 2, perBook = 4, prefer = null } = {}) {
  const want = new Map();
  phrases = [...new Set(phrases)];
  for (const k of keys(question)) want.set(k, 1);
  for (const p of phrases) for (const k of keys(p)) want.set(k, (want.get(k) || 0) + 1.15);
  const exact = [...new Set(phrases.map(fold).filter(p => p.length > 5))], wins = [];
  const query = keys(question), numbers = digits(question).match(/\d+/g) || [];
  sources.forEach((src, rank) => windows(src, rank, Math.max(64, size), wins));
  const df = new Map();
  for (const w of wins) { w.k = new Map(); for (const x of words(w.text)) { const k = stem(x.f); if (want.has(k)) w.k.set(k, (w.k.get(k) || 0) + 1); } for (const k of w.k.keys()) df.set(k, (df.get(k) || 0) + 1); w.f = ' ' + fold(w.text) + ' '; }
  for (const w of wins) {
    let s = 0;
    for (const [k, c] of w.k) s += want.get(k) * Math.log(1 + wins.length / df.get(k)) * Math.min(c, 3) ** .5;
    for (const p of exact) if (w.f.includes(' ' + p + ' ')) s += 5;
    if (query.length > 1) {
      const coverage = query.filter(k => w.k.has(k)).length / query.length;
      s += 3.5 * coverage * coverage;
    }
    if (numbers.length && s > 0) {
      const found = new Set(digits(w.text).match(/\d+/g));
      for (const number of numbers) if (found.has(number)) s += 4;
    }
    w.relevant = s > 0;
    // the sources themselves before those who quote them today
    w.score = s * (w.src.chapter ? 1.45 : prefer && prefer.test(w.src.title) ? 1.3 : 1) * (w.src.main === false ? .85 : 1) * (w.src.died && w.src.died < 1200 ? 1.12 : 1) + Math.max(0, 1.6 - w.rank * .08);
  }
  wins.sort((a, b) => b.score - a.score);
  const page = new Map(), book = new Map(), out = new Set(), repeats = new Set();
  const withEvidence = new Set(wins.filter(w => w.relevant).map(w => w.src.aisle || 0));
  const take = w => {
    const p = w.src.b + '/' + w.src.p, np = page.get(p) || 0, nb = book.get(w.src.b) || 0;
    if (out.has(w) || np >= perPage || nb >= perBook || w.score <= 0) return false;
    const aisle = w.src.aisle || 0;
    if (!w.relevant && withEvidence.has(aisle)) return false;
    // Keep parallel schools, lexicon entries and independent voices. Within the same
    // scope send an identical window only once. Never fold digits or negations here.
    const key = [aisle, w.src.cat || '', w.src.author || '', w.text.replace(/\s+/g, ' ').trim()].join('\0');
    if (repeats.has(key)) return false;
    repeats.add(key);
    page.set(p, np + 1); book.set(w.src.b, nb + 1); out.add(w); return true;
  };
  // every aisle that was searched on purpose gets a seat, so one school never speaks for all
  const aisles = [...new Set(sources.map(s => s.aisle).filter(Boolean))], floor = (wins[0]?.score || 0) * .3;
  // First give each shelf a place, then spend any remaining space on depth.
  for (let round = 0; round < 2; round++) for (const a of aisles) {
    if (out.size >= max) break;
    for (const w of wins) if (w.src.aisle === a && w.score >= floor && take(w)) break;
  }
  for (const w of wins) { if (out.size >= max) break; take(w); }
  return [...out].sort((a, b) => b.score - a.score);
}

// the question stripped to the words a book could contain
export const core = q => q.replace(/[؟?!.،؛:«»"“”()]/g, ' ').replace(/\s+/g, ' ').trim().split(' ').filter(w => !/^(ما|ماذا|من|هل|كيف|لماذا|متى|أين|اين|كم|أي|اي|هو|هي|هم|حكم|معنى|معني|الفرق|بين|وهل|ومتى|ومن|وما|حديث|صحيح|يصح|اشرح|لي|عن|قصة|أقوال|العلماء|رأي|تعريف|كان|كانوا|يجوز|سبب|أفضل|سمي|بهذا|الاسم)$/.test(w)).slice(0, 6).join(' ');
// «يرى النصوص أن كذا» says nothing: the sentence begins where the matter begins
const HOLLOW = /^و?[يت](?:ُ)?(?:رى|ذكر|شير|بيّ?ن|وضح|دل|فيد|ؤكد|تضح من|ظهر من|فهم من)\s+(?:هذه\s+|بعض\s+)?(?:ال)?(?:نصوص|نص|مصادر|اقتباسات|اقتباس|مقاطع)(?:\s+(?:المرقمة|السابقة|المذكورة))?\s+(?:إلى\s+|على\s+)?أنّ?\s+/;
export const tidy = s => (s || '').replace(/[*_`]+/g, '').replace(/\s+/g, ' ').trim().replace(HOLLOW, '').replace(/(^|\s)أن (?=(?:لا )?(?:ينبغي|يجب|يجوز|يستحب|يسن|يكره|يحرم)\s)/g, '$1أنه ');

// the same question asked with other little words: kept in order, because order carries meaning
const LIGHT = new Set('ما ماذا هل حكم هو هي يجوز كان قد عن يا لي اريد اخبرني معني المقصود ممكن من فضلك رجاء السلام عليكم ورحمه الله وبركاته شو ايش'.split(' '));
export const gist = q => words(q).map(w => w.f).filter((w, i) => !LIGHT.has(w) || (w === 'من' && i === 0)).map(stem).join(' ');

// The same words from two books are one voice with two witnesses: the second point joins the first.
// Judged by the quotations, never by the claims alone, so that two schools are never made into one.
const alike = (a, b) => { const x = new Set(keys(a)), y = new Set(keys(b)); let n = 0; for (const k of x) n += y.has(k); return n / Math.max(1, Math.max(x.size, y.size)); };
export function merge(points) {
  const out = [];
  for (const p of points) {
    const twin = out.find(o => signals(p.text) === signals(o.text) && p.cites.every(c => o.cites.some(d => {
      if (c.cat >= 14 && c.cat <= 17 && d.cat >= 14 && d.cat <= 17 && c.cat !== d.cat) return false;
      if (signals(c.quote) !== signals(d.quote)) return false;
      // A passage can support several independent points even if the quotations coincide.
      return alike(o.text, p.text) >= .4 && (d.quote === c.quote || alike(d.quote, c.quote) >= .8);
    })));
    if (!twin) out.push({ ...p, cites: p.cites.slice(0, 3) });
    else for (const c of p.cites) if (twin.cites.length < 3 && !twin.cites.some(d => d.b === c.b)) twin.cites.push(c);
  }
  return out;
}

// Vowel marks double the length of a text for a model and tell it little. It reads without them;
// the quotation it brings back is found in the page and shown with the page's own vowels.
export const light = t => (t || '').replace(MARKS, '');
