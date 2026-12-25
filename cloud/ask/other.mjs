// The other saying. Where a matter is known to be disputed and the answer shows one side, the books are searched again for a text that rules otherwise in the
// very same matter; it is judged, and shown in its own words under the answer. If none is found the reader is still told that there may be one.
import { ready } from './ready.mjs';
import { answered, clean, flat, inside, nearest, numbers, placed, sentences } from './engine.mjs';
const SIDES = ['اختلف', 'خلاف', 'قولان', 'أقوال', 'جمهور', 'ذهب', 'مذهب', 'أجاز', 'كره'], ROOM = { 4: 12, 5: 12, 19: 12, 6: 7, 0: 4, 1: 4, 2: 4, 3: 4 };
const wayIn = x => x.split(/[؛;]/).map(c => [...new Set(c.split('/').map(flat).filter(Boolean))]).filter(c => c.length);
const DIFFERS = i => ({ type: 'noul', instructions: `هل يصرح النص ${i} بقول لأهل العلم في مسألة القارئ نفسها يخالف حكم الجواب المعروض عليه؟` });
/** The chosen words are judged alone, by two that work differently: the one marks whether they may stand under the answer as another saying in the same
 *  matter, the other whether they say what was looked for. On 32 texts labelled by hand the two together let 14 of 16 true ones pass and 1 of 16 false ones;
 *  that one named nothing of the matter («selling that is lawful»), hence the third condition, which costs nothing: the words name what was asked about */
export const MAY = `أمامك سؤال قارئ، والجواب الذي عرض عليه، ثم كلام من كتاب. نريد أن نعرض هذا الكلام تحت الجواب بعنوان: قول آخر في المسألة. اكتب رقما واحدا من ٠ إلى ١٠٠ فقط:
١٠٠ إذا كان الكلام عن مسألة القارئ نفسها ويصرح بأن من العلماء من قال بحكم يخالف حكم الجواب.
٠ إذا كان الكلام عن مسألة أخرى ولو أشبهتها، أو كان يوافق الجواب، أو لم يتضح من الكلام وحده عن أي شيء يتكلم، أو كان القول شاذا مردودا.`;
export const mayStand = async (x, { ask, clef }) => {
  const state = `سؤال القارئ:\n${flat(x.q).slice(0, 320)}\n\nالجواب المعروض عليه:\n${flat(x.lead).slice(0, 260)}\n\nالكلام، من ${x.title.slice(0, 50)}:\n${flat(x.quote).slice(0, 620)}`, mark = +((/\d+/.exec((await ask('judge', MAY, state, 12)).replace(/[٠-٩]/g, c => '٠١٢٣٤٥٦٧٨٩'.indexOf(c))) || [0])[0]); if (mark < 50) return [mark];
  const r = await clef('clef-2', state, { same: { type: 'noul', instructions: 'هل يتكلم هذا الكلام وحده عن المسألة نفسها التي سأل عنها القارئ، لا عن مسألة أخرى تشبهها؟' }, says: { type: 'noul', instructions: `هل يذكر هذا الكلام أن من العلماء من قال بهذا القول أو بمعناه: «${flat(x.said[0] || '').slice(0, 160)}»؟` } }, 'may'); return [mark, +r.same.noul.toFixed(2), +r.says.noul.toFixed(2), r.same.noul >= .35 && r.says.noul >= .35];
};
const POINT = 'أمامك سؤال قارئ، وجواب عرض عليه، ثم نص من كتاب جمله مرقمة. اكتب أرقام الجمل المتتابعة التي تصرح بالقول المخالف للجواب ومن قال به، من جملة إلى ثلاث، مفصولة بفواصل، بلا شرح. واكتب ٠ إن لم يكن في النص قول مخالف.';
/** the other saying put in the words of the books, so that it can be looked for. It is never shown: only a text that is found and says it */
export const TURN = `أمامك سؤال قارئ وجواب أخذ بأحد أقوال أهل العلم. المطلوب عبارات بحث تعثر على القول الآخر المعروف في المسألة نفسها. لا تجب ولا ترجح. اكتب أربعة أسطر فقط بلا ترقيم ولا شرح:
1 القول الآخر كما يرد في كتب الفقه، جملة قصيرة فيها الحكم المخالف وسببه.
2 القول الآخر بعبارة ثانية مما يكتبه المفتون.
3 بحث: مفهومان أو ثلاثة بينها علامة ؛ وكل مفهوم كلمتان أو ثلاث مترادفة بينها / ، والأخير ألفاظ الحكم المخالف.
4 بحث ثان بألفاظ القدماء، بالشكل نفسه.
مثال، لسؤال عن مس المصحف بلا وضوء وجواب بالتحريم:
يجوز للمحدث مس المصحف لأنه لا دليل صريح على المنع وهو قول الظاهرية
لا يشترط الوضوء لمس المصحف
مس/يمس؛ مصحف/المصحف؛ يجوز/جائز/لا بأس
محدث/حدث؛ مصحف/قرآن؛ أجاز/رخص/داود`;
export async function dissent(B, q, a, plan, { ask, embed, clef, all = null }) {
  if (!clef) return null; const T = (await ask('quick', TURN, `السؤال: ${q.slice(0, 500)}\nالجواب: ${flat(a.lead).slice(0, 300)}`, 170)).split('\n').map(x => x.replace(/^\s*[\d٠-٩]+\s*[.\-–):]?\s*/, '').trim()).filter(Boolean), said = T.filter(l => !/[؛;]/.test(l)).slice(0, 2), old = (plan || []).filter(l => /[؛;]/.test(l)).slice(0, 1).map(wayIn);
  const ways = T.filter(l => /[؛;]/.test(l)).slice(0, 2).map(wayIn).filter(w => w.length); if (!said.length || !(ways.length + old.length)) return null; await B.open();
  const found = await B.look([...ways, ...old.map(w => [...w.slice(0, 3), SIDES])], s => ROOM[s] || 0), P = (await B.read([...new Set([...found.values()].flat().map(x => x[0]))])).map(answered).filter(x => !ready(x) && (x.b !== a.from?.b || x.p !== a.from?.p));
  const L = []; for (const x of await nearest(embed, said.map(flat), P, b => B.names[b]?.[0] || '')) { if (L.length >= 16) break; if (L.filter(y => y.b === x.b).length < 2) L.push(x); } if (!L.length) return null;
  const top = `سؤال القارئ:\n${q.slice(0, 500)}\n\nالجواب المعروض عليه:\n${flat(a.lead).slice(0, 420)}\n\n`, r = await clef('clef-flash', `${top}${L.map((x, i) => `${i + 1}) من ${clean(B.names[x.b][0]).slice(0, 44)}: ${flat(x.text).slice(0, 330)}`).join('\n')}`, Object.fromEntries(L.map((_, i) => ['d' + (i + 1), DIFFERS(i + 1)])), 'differs');
  const best = L.map((x, i) => ({ x, v: r['d' + (i + 1)]?.noul ?? 0 })).filter(y => y.v >= .45).sort((y, z) => z.v - y.v).slice(0, 3), seen = [];
  for (const { x, v } of best) {
    const text = [x.text, x.after?.text || ''].join(' ').replace(/\s*[([]\s*¬[^)\]]{0,6}[)\]]/g, ''), S = sentences(text, 1300); if (!S.length) continue; seen.push([B.names[x.b][0].slice(0, 24), +v.toFixed(2)]);
    const ids = numbers(await ask('quick', POINT, `${top}النص:\n${S.map((s, i) => `${i + 1}. ${s}`).join('\n')}`, 20)).filter(n => S[n - 1]).slice(0, 3).sort((m, n) => m - n); if (!ids.length) continue; while (ids[0] > 1 && S.cont.has(ids[0] - 1)) ids.unshift(ids[0] - 1);
    const quote = ids.map((n, k) => (k && n !== ids[k - 1] + 1 ? '… ' : '') + S[n - 1]).join(' '); if (quote.length < 30) continue; const bare = flat(quote), named = ways.concat(old).some(w => w.slice(0, 2).some(c => c.some(y => bare.includes(y.replace(/^ال/, '')))));
    if (all) { all.push({ title: clean(B.names[x.b][0]), at: placed(x), v, quote, said, ways, named, lead: a.lead }); continue; } if (!named) { seen.at(-1).push('unnamed'); continue; }
    const may = await mayStand({ q, lead: a.lead, title: clean(B.names[x.b][0]), quote, said }, { ask, clef }); seen.at(-1).push(...may); if (!may.at(-1) || may.length < 4) continue; const n = B.names[x.b] || []; return { b: x.b, p: x.p, title: clean(n[0] || ''), author: n[1] || '', at: placed(x), of: 'book', chapter: inside(x, quote), quote, here: false, seen, said };
  } return { none: true, seen, said };
}
