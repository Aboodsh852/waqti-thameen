// The open encyclopedia of hadiths (HadeethEnc.com): 3,582 hadiths, each with its grade, its source, its meaning in easy words, its strange words
// and what is learned from it. Its owners let it be shown freely if it is not changed and its source is named with a link; so it is copied as it stands.
import { key, words } from './shelf.mjs';
import { align, tokens } from './sayings.mjs';
// «لأهله» is not «لأهلي»: most of the words must be the very words
const plainly = w => w.replace(/^(و|ف)(?=.{3})/, ''), very = (Q, t) => { const T = new Set(tokens(t).map(plainly)); return Q.filter(w => T.has(plainly(w))).length / Q.length; };
const inflate = async z => new TextDecoder().decode(await new Response(new Blob([z]).stream().pipeThrough(new DecompressionStream('deflate-raw'))).arrayBuffer());
const ar = n => String(n).replace(/\d/g, d => '٠١٢٣٤٥٦٧٨٩'[d]);

export class Hadiths {
  constructor(store, name = 'had', at = 'w/') { this.store = store; this.at = at + name; this.kept = new Map(); }
  open() { return this.opening ||= this.load().catch(e => { this.opening = null; throw e; }); }
  async load() { const [k, i, m] = await Promise.all(['.key', '.idx', '.json'].map(f => this.store.get(this.at + f))), n = k.byteLength / 6; this.keys = new Uint32Array(k, 0, n); this.ids = new Uint16Array(k, n * 4, n); const l = new Uint32Array(i); this.from = new Float64Array(l.length + 1); for (let j = 0; j < l.length; j++) this.from[j + 1] = this.from[j] + l[j]; Object.assign(this, JSON.parse(new TextDecoder().decode(m))); return this; }
  under(w) { const k = key(w), K = this.keys, out = []; let a = 0, z = K.length; while (a < z) { const m = (a + z) >> 1; if (K[m] < k) a = m + 1; else z = m; } for (; a < K.length && K[a] === k; a++) out.push(this.ids[a]); return out; }
  async entry(i) { const b = Math.floor(i / this.block); if (!this.kept.has(b)) { const p = this.store.range(this.at + '.bin', this.from[b], this.from[b + 1] - this.from[b]).then(inflate).then(t => t.split('\n').map(l => JSON.parse(l))); this.kept.set(b, p); p.catch(() => this.kept.delete(b)); if (this.kept.size > 24) this.kept.delete(this.kept.keys().next().value); } return (await this.kept.get(b))[i % this.block]; }
  /** the entry whose hadith says these words */
  async find(text, { least = .8 } = {}) {
    await this.open(); const Q = tokens(text); if (Q.length < 2) return null; if (Q.length < 3 && !Q.every(w => w.length > 3)) return null; const W = [...new Set(words(text))], score = new Map(); for (const w of W) { const L = this.under(w), v = Math.log(1 + this.n / (L.length + .5)); for (const i of L) score.set(i, (score.get(i) || 0) + v); }
    const top = [...score].sort((a, b) => b[1] - a[1]).slice(0, 8), E = await Promise.all(top.map(x => this.entry(x[0]))); let best = null; for (const e of E) { const h = align(Q, e.x) || e.t && align(Q, e.t); if (h && h.score >= (Q.length < 3 ? .99 : least) && very(Q, (e.x || '').slice(h.a, h.z)) >= (Q.length < 9 ? .8 : .7) && (!best || h.score > best.score + .02)) best = { ...e, score: h.score, exact: h.exact }; } return best;
  }
}
// ---------------------------------------------------------------- the four Sunan, with the words of three scholars on each hadith (open data, the Unlicense)
const MEN = { a: 'الألباني', u: 'شعيب الأرناؤوط', z: 'زبير علي زئي' }, good = g => /^(صحيح|حسن|إسناده (صحيح|حسن)|متفق|رواه)/.test(g);
/** { verdict, lead, split } from the entry's gradings */
export function scholars(e) {
  const L = Object.entries(e.g).map(([k, g]) => ({ who: MEN[k], g, ok: good(g) })), yes = L.filter(x => x.ok), no = L.filter(x => !x.ok), say = x => `${x.who} (${x.g})`, join = A => A.length < 2 ? A.join('') : A.slice(0, -1).join('، ') + '، و' + A.at(-1), at = `وهو في ${e.s} برقم ${ar(e.n)}`;
  if (!no.length) { const best = yes.find(x => /متفق|رواه/.test(x.g)) || yes[0]; return { verdict: 'good', split: false, lead: `${/متفق|رواه/.test(best.g) ? 'حديث صحيح، ' + best.g : /حسن/.test(yes[0].g) && !/صحيح/.test(yes[0].g) ? 'حديث حسن' : 'حديث صحيح'}: قبِله ${join(yes.map(say))}، ${at}.` }; }
  if (!yes.length) return { verdict: no.every(x => /موضوع/.test(x.g)) ? 'none' : 'weak', split: false, lead: `حديث ضعيف: ضعّفه ${join(no.map(say))}، ${at}.` }; return { verdict: 'split', split: true, lead: `اختلف فيه أهل الحديث: قبِله ${join(yes.map(say))}، وضعّفه ${join(no.map(say))}، ${at}.` };
}
export const citeSunan = e => ({ b: 0, p: 0, title: e.s, author: 'أحكام المحدثين من مجموعة hadith-api المفتوحة', at: 'حديث ' + ar(e.n), of: 'web', url: 'https://github.com/fawazahmed0/hadith-api', quote: e.x, here: false });

const link = e => `https://hadeethenc.com/ar/browse/hadith/${e.id}`;
export const cite = (e, quote) => ({ b: 0, p: 0, title: 'موسوعة الأحاديث النبوية', author: 'HadeethEnc.com', at: 'حديث ' + ar(e.id), of: 'web', url: link(e), quote, here: false });
const list = t => t.split(/\n+/).map(x => x.trim()).filter(Boolean);
/** the grade in a sentence, from its own two fields */
export const graded = e => `${/^صحيح/.test(e.g) ? 'حديث ' + e.g : /^حسن/.test(e.g) ? 'حديث ' + e.g : e.g}${e.k ? '، ' + e.k.replace(/[.،\s]+$/, '') : ''}.`;
/** the points an entry gives: its meaning, its words, what is learned */
export const points = (e, { meaning = true, most = 6 } = {}) => [...(meaning && e.e ? [{ text: 'معنى الحديث', kind: 'rest', cites: [cite(e, e.e)] }] : []), ...(/[ء-ي]{3}/.test(e.w) ? [{ text: 'معاني الكلمات', kind: 'words', cites: [cite(e, list(e.w).join('؛ '))] }] : []), ...(e.b ? [{ text: 'مما يستفاد منه', kind: 'rest', cites: [cite(e, list(e.b).slice(0, most).join(' '))] }] : [])];
