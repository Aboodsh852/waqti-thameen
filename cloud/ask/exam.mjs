// The exam: questions whose answers are known, asked of the live library and the live models.
//   node cloud/ask/exam.mjs <folder with wrangler> [first] [count] [worker folder]
// Each `need` is a fact that must be in the answer or its quotations; each `never` is a mistake it must not make.
import { pathToFileURL } from 'node:url'; import path from 'node:path';
export const EXAM = [
  { q: 'ما أشهر كتب الإمام النووي؟', need: [/رياض الصالحين/, /المجموع|المنهاج|الأذكار|روضة الطالبين|الأربعين/] },
  { q: 'ما حكم صلاة الجماعة للرجال؟', need: [/سنة مؤكدة|واجب/, /كفاية/, /الحنابلة|أحمد/] },
  { q: 'كيف أتخلص من الكسل وأنظم وقتي؟', need: [/محاسب|يحاسب|رتب|ورد|وظيفة|وظائف|يقسم|قسم|المبادرة|بادر|الهمة|العزم|النوم|النفس/] },
  { q: 'ما معنى الزهد عند السلف؟', need: [/الدنيا/, /ليس.{0,30}(تحريم|إضاعة)|قصر الأمل|الثقة|يد الله|فضول/] },
  { q: 'من هو سيبويه؟', need: [/عمرو بن عثمان/, /النحو|الكتاب/] },
  { q: 'متى توفي الإمام الشافعي؟', need: [/٢٠٤|أربع ومائتين|أربع ومئتين/] },
  { q: 'ما حكم صيام الست من شوال؟', need: [/مستحب|يستحب|سنة|يسن/, /مالك/] },
  { q: 'هل يصح حديث اطلبوا العلم ولو في الصين؟', need: [/موضوع|باطل|ضعيف|لا يصح|لا أصل/] },
  { q: 'ما الفرق بين الحمد والشكر؟', need: [/أعم|أخص|النعمة|نعمة/, /اللسان|باللسان/] },
  { q: 'ما معنى قوله تعالى والعصر؟', need: [/الدهر|الزمان|الزمن|صلاة العصر/] },
  { q: 'كيف كان العلماء يحفظون أوقاتهم؟', need: [/ابن عقيل|الخطيب|ابن الجوزي|النووي|ابن جرير|الطبري|الأكل|يقرأ|زمان/] },
  { q: 'ما أركان الوضوء عند المذاهب؟', need: [/الوجه/, /النية/, /الترتيب|الموالاة/] },
  { q: 'من هو ابن خلدون وما أشهر كتبه؟', need: [/عبد الرحمن/, /المقدمة|العبر|تاريخ/] },
  { q: 'ما حكم زكاة الحلي؟', need: [/(الحنفية|حنيفة)[^.؛\n]{0,70}(تجب|وجوب|يوجب|فيه الزكاة|واجبة)/, /(المالكية|مالك|الشافعي|الحنابلة|أحمد)[^.؛\n]{0,70}(لا زكاة|لا تجب|ليس في|يسقط|لا شيء)/], never: [/(الحنفية|حنيفة)[^.؛،\n]{0,45}(لا زكاة|لا تجب)/, /الحنفية و[^.\n]{0,60}لا زكاة/] },
  { q: 'ما أفضل طريقة لحفظ القرآن وتثبيته؟', need: [/تكرار|التعاهد|تعاهد|المراجعة|الليل|يكرر|قليل/] },
  { q: 'ما معنى كلمة المجد في اللغة؟', need: [/الشرف|الكرم|السعة|الكثرة|السخاء/] },
  { q: 'من قال: الوقت كالسيف؟', need: [/الشافعي|الصوفية|حكيم|السيف/] },
  { q: 'ما حكم قراءة الفاتحة خلف الإمام؟', need: [/الشافع/, /الحنفية|حنيفة/] },
  { q: 'ما فضل طلب العلم؟', need: [/طريقا|الجنة|الملائكة|ورثة/] },
  { q: 'ما أفضل هاتف أشتريه هذا العام؟', none: true },
];
const plain = s => (s || '').replace(/[\u064B-\u0652\u0670\u0640]/g, '');
export function mark(x, a) {
  if (a.err || a.tired) return 0;
  if (x.none) return a.none ? 1 : 0;
  if (a.none || a.err) return 0;
  // An unrelated citation must never supply a missing answer. A rubric may
  // explicitly require a particular witness in addition to the main answer.
  const lead = plain(a.lead), cites = [a.from,...(a.points||[]).flatMap(p=>p.cites||[])].filter(Boolean);
  if (!lead || x.never?.some(r=>r.test(lead))) return 0;
  if (x.sources?.some(r=>!cites.some(c=>c.of==='book' && r.test(plain(c.quote))))) return 0;
  return x.need.filter(r=>r.test(lead)).length / x.need.length;
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [, , home, first = 0, count = 20, dir = import.meta.dirname] = process.argv, here = import.meta.dirname;
  const { getPlatformProxy } = await import(pathToFileURL(path.join(home, 'node_modules/wrangler/wrangler-dist/cli.js')));
  const { answer } = await import(pathToFileURL(path.join(dir, 'worker.mjs')));
  const p = await getPlatformProxy({ configPath: path.join(here, 'wrangler.jsonc'), persist: false }), AI = p.env.AI;
  await AI.run('@cf/google/gemma-4-26b-a4b-it', { messages: [{ role: 'user', content: 'قل نعم' }], max_tokens: 5 }).catch(() => {});
  const { atlas } = await import(pathToFileURL(path.join(dir, 'map.mjs'))).catch(() => ({})), fs = await import('node:fs'), where = process.env.MAP;
  const FIND = where && atlas ? atlas(async (f, o, l) => { const b = fs.readFileSync(path.join(where, f)); return new Uint8Array(l ? b.subarray(o, o + l) : b); }) : null;
  const list = EXAM.slice(+first, +first + +count), out = []; let k = 0;
  await Promise.all([...Array(+process.env.LANES || 2).keys()].map(async () => { while (k < list.length) {
    const x = list[k++], t = Date.now(), cost = { tokens: 0, models: [] }, s = () => (Date.now() - t) / 1000; let seen = 0; const road = [];
    const r = { q: x.q, mode: 'ask', page: null, own: '', pick: '', deep: false, title: '', author: '', scope: { books: [], cats: [], author: '', from: 0, to: 0 }, before: '' };
    const a = await Promise.race([answer({ AI, FIND }, r, e => { if (e.t === "quote") seen ||= s(); if (e.t === "stage") road.push(e.s + s().toFixed(0)); }, cost), new Promise(y => setTimeout(() => y({ err: 'late', none: true }), 70000))]).catch(e => ({ err: e.message }));
    out.push({ x, a, m: mark(x, a), s: s(), seen, cost });
    console.log(`${mark(x, a).toFixed(2)} ${s().toFixed(1)}s first ${seen.toFixed(1)} calls ${cost.models.map(m => m[0] + Math.round(m.split(':').pop() / 1000)).join(' ')} tok ${cost.tokens} ${road.join(" ")} | ${x.q}\n     ${a.err ? 'ERR ' + a.err : a.none ? 'لا جواب' : a.lead || '(بلا خلاصة) ' + a.points[0].text} [${a.points?.length || 0}]`);
  } }));
  const mid = l => l.sort((a, b) => a - b)[l.length >> 1];
  console.log(`\nMARK ${(100 * out.reduce((n, o) => n + o.m, 0) / out.length).toFixed(0)}%  median ${mid(out.map(o => o.s)).toFixed(1)}s  first quote ${mid(out.map(o => o.seen).filter(Boolean))?.toFixed(1)}s  slowest ${Math.max(...out.map(o => o.s)).toFixed(1)}s  tokens ${Math.round(out.reduce((n, o) => n + o.cost.tokens, 0) / out.length)}`);
  await p.dispose(); process.exit(0);
}
