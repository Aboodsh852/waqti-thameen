// Who may marry whom. A family is a small tree: every one has a father and a mother, some were nursed by another woman, some are married. The degrees that
// forbid are few and known, so they are reckoned here, never guessed: all the models we tried took a niece for the grandchild of an aunt.
// A model is used only to read a long story into the tree, and only when two of them read it to the same end.
const N = s => (s || '').replace(/[\u064b-\u0652\u0670\u0640\u200e\u200f]/g, '').replace(/[أإآٱ]/g, 'ا').replace(/ى/g, 'ي').replace(/[؟?!]/g, ' ؟ ').replace(/\s+/g, ' ').trim();

export class Tree {
  constructor() { this.n = 0; this.up = []; this.sex = []; this.f = []; this.m = []; this.milk = []; this.wed = []; }
  add(sex = '') { this.up.push(this.n); this.sex.push(sex); this.f.push(null); this.m.push(null); return this.n++; }
  id(x) { while (this.up[x] !== x) x = this.up[x]; return x; }
  /** two names of one person */
  same(a, b) { a = this.id(a); b = this.id(b); if (a === b) return a; this.up[b] = a; this.sex[a] ||= this.sex[b]; const f = this.f[b], m = this.m[b]; if (f !== null) this.father(a, f); if (m !== null) this.mother(a, m); return a; }
  father(c, x = null) { c = this.id(c); if (this.f[c] === null) return this.f[c] = x === null ? this.add('m') : this.id(x); return x === null ? this.id(this.f[c]) : this.same(this.f[c], x); }
  mother(c, x = null) { c = this.id(c); if (this.m[c] === null) return this.m[c] = x === null ? this.add('f') : this.id(x); return x === null ? this.id(this.m[c]) : this.same(this.m[c], x); }
  /** tie: full, pat (of the father), mat (of the mother) */
  sibling(a, sex, tie = 'full', b = this.add(sex)) { if (tie !== 'mat') this.father(b, this.father(a)); if (tie !== 'pat') this.mother(b, this.mother(a)); return b; }
  child(a, sex, b = this.add(sex)) { this.sex[this.id(a)] === 'f' ? this.mother(b, a) : this.father(b, a); return b; }
  /** state: on, divorced, dead; near: did he enter upon her (true, false, null unknown) */
  marry(man, woman, state = 'on', near = null) { const w = { h: man, w: woman, state, near }; this.wed.push(w); return w; }
  spouse(a, state = 'on') { a = this.id(a); const man = this.sex[a] === 'm', old = this.wed.find(x => this.id(man ? x.h : x.w) === a && x.state === state); if (old) return man ? old.w : old.h; const b = this.add(man ? 'f' : 'm'); this.marry(man ? a : b, man ? b : a, state); return b; }
  /** times: how many (null unknown); late: after the two years */
  nurse(child, woman, { times = null, late = false, husband = null } = {}) { this.milk.push({ c: child, w: woman, times, late, husband }); }
  /** the man whose milk it is: her husband, or the father of her children */
  owner(k) { if (k.husband !== null) return this.id(k.husband); const w = this.id(k.w), L = new Set(this.wed.filter(x => this.id(x.w) === w).map(x => this.id(x.h))); for (let c = 0; c < this.n; c++) if (this.id(c) === c && this.m[c] !== null && this.id(this.m[c]) === w && this.f[c] !== null) L.add(this.id(this.f[c])); if (L.size > 1) this.unsure = 'صاحب اللبن'; return L.size ? [...L][0] : (k.husband = this.spouse(w)); }
  /** all who are above him, by blood and by milk: id → { d: how far, milk } */
  above(a, few) {
    const out = new Map([[this.id(a), { d: 0, milk: false }]]), Q = [this.id(a)]; while (Q.length) { const x = Q.shift(), { d, milk } = out.get(x), go = (y, by) => { if (y === null) return; y = this.id(y); const o = out.get(y); if (!o || o.d > d + 1 || o.d === d + 1 && o.milk && !(milk || by)) { out.set(y, { d: d + 1, milk: milk || by }); Q.push(y); } };
      go(this.f[x], false); go(this.m[x], false); for (const k of this.milk) if (this.id(k.c) === x && !k.late && (few || k.times === null || k.times >= 5)) { go(k.w, true); go(this.owner(k), true); } } return out;
  }
  /** the forbidden degree between two, or null: { da, db, milk }. One of them is above the other, or a child of one who is above the other */
  tie(a, b, few = true) { const A = this.above(a, few), B = this.above(b, few); let best = null; for (const [z, x] of A) { const y = B.get(z); if (!y || Math.min(x.d, y.d) > 1 || !x.d && !y.d) continue; const t = { da: x.d, db: y.d, milk: x.milk || y.milk, via: z }; if (!best || +best.milk - +t.milk > 0 || best.milk === t.milk && best.da + best.db > t.da + t.db) best = t; } return best; }
  /** a man and a woman: { never: why, milk } for ever; { now: why } while another marriage stands; {} allowed */
  between(man, woman, few = true) {
    const same = (x, y) => this.id(x) === this.id(y), t = this.tie(man, woman, few); if (t) return { never: 'kin', ...t };
    for (const x of this.wed) {
      const up = this.above(man, few).get(this.id(x.h)), down = this.above(x.h, few).get(this.id(man)); if (same(x.w, woman) && up?.d) return { never: 'father', milk: up.milk, d: up.d }; if (same(x.w, woman) && down?.d) return { never: 'son', milk: down.milk, d: down.d };
      if (same(x.h, man) && !same(x.w, woman)) { const over = this.above(x.w, few).get(this.id(woman)), under = this.above(woman, few).get(this.id(x.w)); if (over) return { never: 'mother-in-law', milk: over.milk, d: over.d }; if (under && x.near !== false) return { never: 'step', milk: under.milk, d: under.d, near: x.near }; }
    }
    const other = this.wed.find(x => same(x.w, woman) && !same(x.h, man) && x.state === 'on'); if (other) return { now: 'married' };
    for (const x of this.wed) if (same(x.h, man) && !same(x.w, woman)) { const j = this.tie(x.w, woman, few); if (j) return x.state === 'on' ? { now: 'together', ...j } : { was: x.state, ...j }; } return {};
  }
}

// ---------------------------------------------------------------- «بنت بنت خالتها»: a chain of kin read into the tree
// every name of kin: its words, the sex of the one it names, the way it goes (up, down, side, wed), and the step itself
const kin = (re, sex, way, f) => ({ re: new RegExp(`^(?:و|ف|ب|ل|من)?(?:ال)?(?:${re})(ي|ه|ها|ك|نا)?$`), sex, way, f }), ex = s => (T, x) => T.spouse(x, s);
const REL = [
  kin('ابن|ولد', 'm', 'down', (T, x) => T.child(x, 'm')), kin('بنت|ابنت', 'f', 'down', (T, x) => T.child(x, 'f')), kin('حفيد', 'm', 'down', (T, x) => T.child(T.child(x, 'm'), 'm')), kin('حفيدت', 'f', 'down', (T, x) => T.child(T.child(x, 'm'), 'f')),
  kin('اخ|اخو|اخا|اخي|شقيق', 'm', 'side', (T, x, t) => T.sibling(x, 'm', t)), kin('اخت|شقيقت', 'f', 'side', (T, x, t) => T.sibling(x, 'f', t)),
  kin('اب|ابو|ابا|ابي|والد', 'm', 'up', (T, x) => T.father(x)), kin('ام|والدت', 'f', 'up', (T, x) => T.mother(x)), kin('جد', 'm', 'far', (T, x, t) => T.father(t === 'mat' ? T.mother(x) : T.father(x))), kin('جدت', 'f', 'far', (T, x, t) => T.mother(t === 'pat' ? T.father(x) : T.mother(x))),
  kin('عم', 'm', 'far', (T, x, t) => T.sibling(T.father(x), 'm', t)), kin('عمت', 'f', 'far', (T, x, t) => T.sibling(T.father(x), 'f', t)), kin('خال', 'm', 'far', (T, x, t) => T.sibling(T.mother(x), 'm', t)), kin('خالت', 'f', 'far', (T, x, t) => T.sibling(T.mother(x), 'f', t)),
  kin('زوج', 'm', 'wed', ex('on')), kin('زوجت|امرات', 'f', 'wed', ex('on')), kin('ارملت', 'f', 'wed', ex('dead')), kin('مطلقت|طليقت', 'f', 'wed', ex('divorced')), kin('طليق|مطلق', 'm', 'wed', ex('divorced')),
  kin('حمات', 'f', 'far', (T, x) => T.mother(T.spouse(x))), kin('حمو|حما|حمي', 'm', 'far', (T, x) => T.father(T.spouse(x))), kin('كنت', 'f', 'far', (T, x) => T.spouse(T.child(x, 'm'))), kin('ربيبت', 'f', 'far', (T, x) => T.child(T.spouse(x), 'f')), kin('ربيب', 'm', 'far', (T, x) => T.child(T.spouse(x), 'm')),
];
/** «زوجة» is a wife and «زوجه» her husband: the last letter is kept apart */
const word = w => { const x = w.replace(/ة$/, 'ت'); for (const r of REL) { const m = r.re.exec(x); if (m) return { ...r, own: /ة$/.test(w) ? '' : m[1] || '', bare: x }; } return null; };
/** from words[i]: the chain and who it starts from: { list, own, end, milk } */
function chain(W, i) {
  const list = [], begun = i; let own = '', milk = false; for (; i < W.length; i++) {
    let r = word(W[i]); if (!r || list.length && /^(و|ف|ل)(?!لد|الد)/.test(W[i]) && !/^(ولد|والد)/.test(W[i])) break; if (list.length && own) break;
    const item = { ...r, tie: 'full', w: W[i] }; const nx = W[i + 1] || ''; own = r.own; if (/^(ب|ل)?(اخي|ابي)$/.test(r.bare)) own = word(nx) && !/^(و|ف|ل)/.test(nx) ? '' : 'ي'; list.push(item); if (/^(الشقيقه?|الشقيقة|شقيقه?|شقيقة)$/.test(nx)) i++; else if (/^(لاب|لابي|لابيه|لابيها)$/.test(nx)) { item.tie = 'pat'; i++; } else if (/^(لام|لامي|لامه|لامها)$/.test(nx)) { item.tie = 'mat'; i++; } else if (nx === 'من' && /^(الاب|ابي|ابيه|ابيها)$/.test(W[i + 2] || '')) { item.tie = 'pat'; i += 2; } else if (nx === 'من' && /^(الام|امي|امه|امها)$/.test(W[i + 2] || '')) { item.tie = 'mat'; i += 2; }
    if (W[i + 1] === 'من' && /^(الرضاع|الرضاعة|رضاع|الرضاعه)$/.test(W[i + 2] || '')) { item.milk = milk = true; i += 2; } if (own) { i++; break; }
  } if (list.length && !own && /^(الرجل|المراة|المراه|الزوجة|الزوج|رجل|امراة)$/.test(W[i] || '')) { own = /^(المر|الزوجة|امر)/.test(W[i]) ? 'ها' : 'ه'; i++; } return list.length ? { list, own, end: i, milk, size: i - begun } : null;
}
/** «the sister of his brother» may be his sister or nobody to him: it is not read */
const loops = c => c.list.some((x, k) => k && x.way === 'side' && c.list[k - 1].way === 'side');
/** the chain set in the tree, from its owner. A milk brother may stand only at the end from which nothing but his children is named */
function plant(T, x, c) {
  for (let k = c.list.length - 1; k >= 0; k--) {
    const it = c.list[k]; if (!it.milk) { x = it.f(T, x, it.tie); continue; }
    if (it.way === 'side') { const woman = T.add('f'), s = T.add(it.sex); T.nurse(x, woman); T.nurse(s, woman); x = s; if (!c.list.slice(0, k).every(z => z.way === 'down')) return null; } // who nursed with whom is not said
    else if (it.way === 'down') { const s = T.add(it.sex); T.nurse(s, T.sex[T.id(x)] === 'f' ? x : T.spouse(x)); x = s; } else if (it.way === 'up' && it.sex === 'f') { const woman = T.add('f'); T.nurse(x, woman); x = woman; } else return null;
  } return x;
}

// Nothing is read plainly unless every word of the question is known. «The father does not agree to the marriage of his daughter» holds a father, a daughter and a
// marriage, and asks nothing of who may marry whom: on 716 titles of fatwas the loose reading took about 30 such for its own (2026-12-26)
const KNOWN = new Set('هل ما حكم الحكم يجوز ايجوز يصح يحل ايحل يحرم تحل تحرم حلال حرام جائز لا الزواج زواج زواجي نكاح النكاح يتزوج اتزوج تتزوج ينكح انكح ان اخطب خطبه الرجل للرجل رجل لرجل المراه للمراه امراه المتزوج الشخص شخص للشخص الانسان للانسان المسلم للمسلم للمسلمه لي له لها من ب في الاسلام شرعا الشرع الشريعه الاسلاميه الجمع يجمع اجمع بين و او بعد وفاتها وفاته موتها موته طلاقها طلاقه وفاه انتهاء انقضاء عدتها العده اذا محرم محرما المحارم محارم محارمي محارمه محارمها هو هي يعتبر تعتبر يكون تكون يعد تعد اريد اود يريد تريد ممكن يمكن يمكنني بامراه حاليا الان هذا ذلك النسب بالنسب'.split(' '));
const ACTOR = /^(ل|ب)?(الاب|الابن|الاخ|الخال|العم|الجد|الام|الاخت|الخاله|العمه|الجده|البنت)$/, bareWord = w => w.replace(/ة$/, 'ه').replace(/ى$/, 'ي');
const HARD = /رضع|ارضع|رضيع|توفي|مات|طلق(?!ت?ه?$)|انجب|رزق|ثم |كان |كانت |سابق|قبل |زنا|زني|متبني|تبني|حامل|عدة|عدت/;
/** a plain question of kin: { T, man, woman, ask: marry|both|mahram, after, second } or null */
export function plain(q) {
  const t = N(q).replace(/[،,.:;؛«»"()؟?!]/g, ' ').replace(/\s+/g, ' ').trim(), W = t.split(' '); let m;
  const after = /بعد (وفات|وفاة|موت)/.test(t) ? 'dead' : /بعد (طلاق|انتهاء عد|انقضاء عد|ان طلق)/.test(t) ? 'divorced' : ''; const rest = t.replace(/بعد (وفاتها|وفاته|موته|طلاقه|موتها|وفاة زوجتي|طلاقها|انتهاء عدتها|انقضاء عدتها|ان طلقها|ان طلقتها)/g, ' '); if (HARD.test(rest.replace(/(مطلق|طليق|ارمل)[ء-ي]*/g, ' ')) || W.length > 26) return null;
  if ((m = /(?:الجمع|يجمع|اجمع)(?: الرجل| رجل)?(?: في (?:النكاح|الزواج|عصمته|عصمتي|وقت واحد))?(?: في الزواج)? بين /.exec(t))) {
    const L = t.slice(m.index + m[0].length).split(' '); if (/^(ال)?(اختين|شقيقتين)$/.test(L[0])) { const T = new Tree(), man = T.add('m'), a = T.add('f'), b = T.sibling(a, 'f'); T.marry(man, a); return { T, man, woman: b, first: a, ask: 'both' }; }
    if (t.slice(0, m.index).split(' ').some(w => w && !KNOWN.has(bareWord(w)))) return null; let i = 0, base = null; const T = new Tree(), man = T.add('m'); if (/^(المراة|المراه|امراة|امراه|الزوجة|زوجتي|زوجته)$/.test(L[0])) { base = T.add('f'); i = 1; } else return null; if (!/^و/.test(L[i] || '')) return null; L[i] = L[i].replace(/^و(بين)?/, '') || (i++, L[i]); if (L[i] === 'بين') i++; const c = chain(L, i); if (!c || c.own !== 'ها' && c.own !== 'ه') return null; if (L.slice(c.end).some(w => !KNOWN.has(bareWord(w))) || loops(c)) return null; const b = plant(T, base, c); if (b === null) return null; T.marry(man, base); return { T, man, woman: b, first: base, ask: 'both', said: c };
  }
  const want = /(يتزوج|اتزوج|تتزوج|الزواج|زواج|زواجي|نكاح|ينكح|انكح|تحل ل|يحل ل|احل ل|ان اخطب|خطبه|خطبة)/.exec(t), mah = /(محرم|محارم)/.exec(t); if (!want && !mah) return null; const ask = want && !(mah && /محرم|محارم/.test(mah[0]) && !/(يتزوج|اتزوج|زواج)/.test(t)) ? 'marry' : 'mahram';
  // the longest chain that is owned by somebody is the one asked about; the asker himself is the other
  const L = []; for (let i = 0; i < W.length; i++) { const c = chain(W, i); if (c?.own) { L.push(c); i = c.end - 1; } } if (L.length !== 1) return null; const c = L[0], from = c.end - c.size, left = W.filter((_, i) => i < from || i >= c.end), actor = left.find(w => ACTOR.test(bareWord(w)));
  const noun = !left.some(w => /^(يتزوج|اتزوج|تتزوج|ينكح|انكح|نكاح|النكاح|اخطب|خطبه|خطبة|يحل|تحل|ايحل)$/.test(w));
  if (loops(c) || left.some(w => w !== actor && !KNOWN.has(bareWord(w))) || actor && !(c.own === 'ه' || c.own === 'ها') || ask === 'marry' && noun && !(W[from - 1] === 'من' || /^ب(?!نت|نات)/.test(W[from]))) return null; // «the marriage of his daughter» is not «marriage to his daughter» if (c.own === 'ك' || c.own === 'نا') return null;
  // his sex is learned from the one he asks about, or from the husband or wife he names
  const T = new Tree(), me = T.add(''), partner = c.list[0].sex, last = c.list.at(-1), mine = c.own === 'ها' ? 'f' : c.own === 'ه' ? 'm' : last.way === 'wed' ? (last.sex === 'f' ? 'm' : 'f') : partner === 'f' ? 'm' : 'f'; T.sex[me] = mine;
  if (c.own === 'ها' && /(الرجل|رجل|رجلا|لي ان اتزوج|اتزوج)/.test(t) && ask === 'marry') return null; const x = plant(T, me, c); if (x === null || !T.sex[T.id(x)] || T.sex[T.id(x)] === mine) return null; if (after && T.wed.length) { const w = T.wed.find(w => T.id(w.w) === T.id(x) && T.id(w.h) !== T.id(me)) || T.wed.find(w => T.id(w.h) === T.id(me) || T.id(w.w) === T.id(me)); if (w) w.state = after; }
  return { T, man: mine === 'm' ? me : x, woman: mine === 'm' ? x : me, ask, said: c, mine };
}

// ---------------------------------------------------------------- a story, read by a model into facts and by this code into the tree
export const STORY = `أمامك سؤال عن زواج أو رضاع أو محرمية. لا تفت ولا تذكر حكما.
إن لم يكن السؤال: هل يحل لرجل بعينه أن يتزوج امرأة بعينها مع ما بينهما من قرابة أو مصاهرة أو رضاع، أو هل يجمع بينهما، أو هل هو محرم لها؛ بل كان عن رضا الأهل أو الولي أو العقد أو المهر أو الطلاق أو معاملة أو غير ذلك، فاكتب كلمة واحدة: غيره.
وإلا فحول القصة إلى أسطر قصيرة تعرف أصحابها بقرابتهم، بهذا الشكل فقط:
A = رجل
B = بنت عم A
رضاع: B < أم A ، عدد ؟
السؤال: زواج A و B

القواعد:
- كل إنسان مهم له حرف لاتيني كبير، ويعرف بقرابته ممن قبله. ألفاظ القرابة: ابن، بنت، أب، أم، أخ، أخت، جد، جدة، عم، عمة، خال، خالة، زوج، زوجة، أرملة، مطلقة، والمتوفاة من الزوجات: زوجة متوفاة A. وتجوز السلسلة: C = بنت بنت خالة A.
- أول سطر أحد طرفي السؤال: A = رجل، أو A = امرأة.
- من تكرر ذكره في القصة له حرف واحد، ولا يعرف مرتين. فإن رضعت بنت العم ثم سئل عن بنتها: B = بنت عم A، ثم C = بنت B.
- رضاع: الرضيع < المرضعة ، عدد الرضعات رقما أو ؟ إن لم يذكر. ومدة أيام رضاع كثير فاكتب 99. وإن كان الرضيع فوق سنتين فزد كلمة: كبير.
- «رضع مع ابنها» معناه أنه رضع منها. وإن لم يعرف من المرضعة فاكتب: رضاع: مجهول.
- آخر سطر: السؤال: زواج A و C (رجل وامرأة)، أو: جمع B و C (امرأتان عند رجل واحد)، أو: محرم A و C.

مثال: «رضعت من خالتي مرتين، ولها بنت كبيرة لها بنت أريد الزواج منها»
A = رجل
B = خالة A
C = بنت B
D = بنت C
رضاع: A < B ، عدد 2
السؤال: زواج A و D

مثال: «أرضعت زوجتي ابن أختي أسبوعا، ويريد الزواج من ابنتي»
A = رجل
B = زوجة A
C = ابن أخت A
D = بنت B
رضاع: C < B ، عدد 99
السؤال: زواج C و D

مثال: «طلق امرأته ثم تزوج بنت أخيها ثم راجع الأولى»
A = رجل
B = زوجة A
C = بنت أخ B
السؤال: جمع B و C

مثال: «ماتت زوجتي وأريد أن أتزوج أختها»
A = رجل
B = زوجة متوفاة A
C = أخت B
السؤال: زواج A و C`;
/** the lines → the tree, or null where one of them cannot be read */
export function plantStory(v, nursed = true) {
  const T = new Tree(), P = new Map(); let ask = null, milk = 0; const get = c => { if (P.get(c) == null) throw new Error('unknown ' + c); return P.get(c); };
  /** «أم A», «بنت بنت خالة B», «A» */
  const who = t => { const W = N(t).split(' ').filter(Boolean), c = W.pop(); if (!/^[A-Z]$/.test(c || '')) throw new Error('owner ' + t); let x = get(c); if (!W.length) return x; const list = []; for (let i = 0; i < W.length; i++) { const w = W[i].replace(/^(ال)/, ''); if (/^(متوفاة|متوفاه|متوفي|متوفى|ميتة)$/.test(w) && list.at(-1)?.way === 'wed') { list.at(-1).f = ex('dead'); continue; } const r = word(w); if (/^(شقيق|شقيقه|شقيقة)$/.test(w) && list.length) continue; if (/^(لاب|لام)$/.test(w) && list.length) { list.at(-1).tie = w === 'لاب' ? 'pat' : 'mat'; continue; } if (!r) throw new Error('word ' + w); list.push({ ...r, tie: 'full' }); } for (const r of list.reverse()) x = r.f(T, x, r.tie); return x; };
  try {
    for (const l0 of (v || '').split('\n')) {
      const l = l0.replace(/[٠-٩]/g, d => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/[*`]|\([^)]*\)/g, '').trim(); if (!l) continue; let m;
      if ((m = /^([A-Z])\s*=\s*(رجل|ذكر|السائل|امرأة|امراة|أنثى|السائلة)\s*$/.exec(l))) { if (P.has(m[1])) throw new Error('twice'); P.set(m[1], T.add(/رجل|ذكر|السائل$/.test(m[2]) ? 'm' : 'f')); }
      else if ((m = /^([A-Z])\s*=\s*(.+)$/.exec(l))) { if (P.has(m[1])) throw new Error('twice'); let x = null; try { x = who(m[2].replace(/[،,.].*$/, '').replace(/\s+من\s+(زوجها|زوج|رجل|زوجة|امرأة)(\s+(أول|الأول|آخر|أخرى|سابق|السابق|ثان|الثاني))?\s*$/, '')); } catch { /* somebody of no matter: it only counts if he is named again */ } P.set(m[1], x); }
      else if ((m = /^رضاع\s*:\s*([^<]+)<\s*([^،,]+)[،,]?\s*(?:عدد)?\s*(\d+|[؟?])?[^\n]*?(كبير)?\s*$/.exec(l))) { for (const c of m[1].split(/\s+و\s*(?=[A-Z])/)) T.nurse(who(c), who(m[2]), { times: /^\d+$/.test(m[3] || '') ? +m[3] : null, late: !!m[4] }); milk++; }
      else if (/^رضاع/.test(l)) { if (nursed) return null; } else if ((m = /^السؤال\s*:\s*(زواج|جمع|محرم)\s*([A-Z])\s*(?:و|\+|،)\s*([A-Z])/.exec(l))) ask = m; else return null;
    }
    if (!ask) return null; const a = get(ask[2]), b = get(ask[3]), sa = T.sex[T.id(a)], sb = T.sex[T.id(b)]; if (T.id(a) === T.id(b)) return null;
    if (ask[1] === 'جمع') { if (sa !== 'f' || sb !== 'f') return null; const man = T.add('m'); return { T, man, woman: b, first: a, ask: 'both', milk }; }
    if (!sa || !sb || sa === sb) return null; return { T, man: sa === 'm' ? a : b, woman: sa === 'm' ? b : a, ask: ask[1] === 'محرم' ? 'mahram' : 'marry', milk };
  } catch { return null; }
}

// ---------------------------------------------------------------- the verdict in words
const WHAT = t => { const s = t.milk ? ' من الرضاع' : ''; if (!t.da) return (t.db === 1 ? 'بنته' : 'من بنات أولاده') + s; if (!t.db) return (t.da === 1 ? 'أمه' : 'جدته') + s; if (t.da === 1 && t.db === 1) return 'أخته' + s; if (t.da === 1) return (t.db === 2 ? 'بنت أخيه أو أخته' : 'من ذرية أخيه أو أخته') + s; return (t.da === 2 ? 'عمته أو خالته' : 'عمة أو خالة لأحد أصوله') + s; };
const PAIR = t => { const s = t.milk ? ' من الرضاع' : ''; return !t.da || !t.db ? 'إحداهما أم الأخرى أو جدتها' + s : t.da === 1 && t.db === 1 ? 'هما أختان' + s : 'إحداهما عمة للأخرى أو خالة لها، قريبة أو بعيدة' + s; };
/** { ok, forever, why, split, proofs, note }. Nursing of fewer than five times is where the schools part: any of it forbids with Abu Hanifa and Malik, five with al-Shafi'i and Ahmad */
export function verdict(x) {
  const say = few => { const b = x.T.between(x.man, x.woman, few); if (x.ask === 'mahram' && !b.never) return { ok: true, why: b.now || b.was ? 'التحريم بينهما مؤقت، والمحرم من حرمت عليه أبدًا' : 'ليس بينهما نسب ولا رضاع ولا مصاهرة تحرم أبدًا', proof: ['kin'] }; if (x.ask === 'both') { const t = x.T.tie(x.first, x.woman, few); return t ? { ok: false, why: PAIR(t), milk: t.milk, proof: ['together'] } : { ok: true, why: 'ليست إحداهما أختا للأخرى ولا عمة لها ولا خالة', milk: false, proof: ['together', 'rest'] }; }
    if (b.never) { const w = { kin: () => WHAT(b), father: () => (b.d === 1 ? 'زوجة أبيه' : 'زوجة جده') + (b.milk ? ' من الرضاع' : ''), son: () => (b.d === 1 ? 'زوجة ابنه' : 'زوجة أحد أحفاده') + (b.milk ? ' من الرضاع' : ''), 'mother-in-law': () => (b.d === 1 ? 'أم زوجته' : 'جدة زوجته') + (b.milk ? ' من الرضاع' : ''), step: () => (b.d === 1 ? 'بنت زوجته' : 'من بنات أولاد زوجته') + (b.milk ? ' من الرضاع' : '') }[b.never](); return { ok: false, forever: true, why: w, milk: !!b.milk, near: b.never === 'step' && b.near !== true, proof: [b.never === 'father' ? 'father' : 'kin', ...(b.milk ? ['milk'] : [])] }; }
    if (b.now === 'married') return { ok: false, why: 'هي في عصمة زوج', proof: ['kin'] }; if (b.now === 'together') return { ok: false, why: `زوجته ما زالت في عصمته، و${PAIR(b)}`, milk: b.milk, wait: true, proof: ['together'] }; if (b.was) return { ok: true, why: b.was === 'dead' ? 'انتهى زواجه الأول بالوفاة، فزال المانع' : 'انتهى زواجه الأول بالطلاق', wait: b.was === 'divorced', proof: ['together', 'rest'] }; return { ok: true, why: '', proof: ['rest'] }; };
  const any = say(true), five = say(false), same = any.ok === five.ok && any.forever === five.forever; return { ...any, five, split: !same, unsure: x.T.unsure || '', unsaid: x.T.milk.some(k => k.times === null) && !x.said?.milk, milky: !!x.milk || !!x.said?.milk };
}

const TALK = /(زواج|يتزوج|اتزوج|تتزوج|الزواج|نكاح|ينكح|خطب|يحل|تحل|الجمع|يجمع|محرم)/, NURSED = /رضع|رضاع|ارضع/;
/** is this a question of who may marry whom? Then it is read plainly, or by two models (tell: the two of them) that must come to one end. Null: not settled */
export async function reckon(q, tell = null) {
  const t = N(q); if (!TALK.test(t) || /(ميراث|يرث|ترث|تركة|زكاة|نفقة)/.test(t) && !NURSED.test(t)) return null; const x = plain(q); if (x) return { ...verdict(x), ask: x.ask, plain: true };
  const W = t.replace(/[،,.:;؛«»"()؟]/g, ' ').split(/\s+/), kinfolk = W.filter(w => word(w)).length; if (!tell || kinfolk < 2 || !(NURSED.test(t) || /(يتزوج|اتزوج|تتزوج|الزواج من|زواج .{0,20}(من|ب)|الجمع)/.test(t))) return null;
  // «she was nursed with my sister» does not say by whom
  if (NURSED.test(t) && /رضع[ء-ي]* (هو |هي )?مع/.test(t) && !/(رضع[ء-ي]*|رضاع[ء-ي]*) من|ارضع/.test(t)) return null;
  const L = (await tell(STORY, q.slice(0, 900))).map(v => plantStory(v, NURSED.test(t))); if (L.length < 2 || L.some(y => !y)) return null; const V = L.map(y => ({ ...verdict(y), ask: y.ask, T: y.T })), key = v => [v.ask, v.ok, v.forever, v.five.ok, v.five.forever, !!v.milk].join(); if (new Set(V.map(key)).size > 1 || V[0].unsure) return null;
  // a wife who died or was divorced in the story must have left the tree too
  if (/(توفيت|ماتت|وفاة|وفاتها|المتوفاة) ?(زوجت|زوجة|زوجه)?|طلق/.test(t) && !V[0].ok && !V[0].forever && V[0].ask === 'marry' && V[0].T.wed.every(w => w.state === 'on')) return null; return { ...V[0], T: undefined };
}
