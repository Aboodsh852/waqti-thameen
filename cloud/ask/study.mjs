import { carry, depends, demands } from './context.mjs';
// The answer from the books' own words. A small model finds the heart of the question and points at line numbers;
// every sentence the reader sees is copied from a fatwa or a book by this code, never written by a model.
import { Shelf, bucket, far, key, plain, stem, walk, words } from './shelf.mjs';
import { Stacks } from './stacks.mjs';

export const flat = t => (t || '').replace(/\s+/g, ' ').trim(), digits = s => s.replace(/[٠-٩]/g, d => '٠١٢٣٤٥٦٧٨٩'.indexOf(d));
export const numbers = s => { const o = []; for (const m of digits(s).matchAll(/(\d+)(?:\s*[-–—]\s*(\d+))?/g)) for (let i = +m[1]; i <= Math.min(+(m[2] || m[1]), +m[1] + 9); i++) o.push(i); return [...new Set(o)]; };
const STOP = new Set(words('ما هو هي من في عن على إلى هل كيف متى أين ماذا لماذا أن إن كان كانت يكون هذا هذه ذلك التي الذي أو ثم مع بعد قبل عند إذا لو قد لا لم لن كل بعض غير بين حتى أنا أنت نحن هم له لها حكم يجوز شرعا الشرع الإسلام السؤال مسألة رجل شخص'));

export const PLAN = `أنت باحث في كتب الفقه والعلم الشرعي. اقرأ سؤال القارئ (قد يكون عاميا أو قصة طويلة) وحدد المسألة التي يسأل عنها فعلا، بعيدا عن تفاصيل لا تغير الحكم. لا تجب عنها. اكتب سبعة أسطر فقط بلا ترقيم ولا شرح:
1 المسألة نفسها كعنوان فتوى، بشرطها المؤثر.
2 المسألة بألفاظ أخرى مما يستعمله الفقهاء.
3 المسألة الأعم التي يندرج تحتها السؤال.
4 بحث في المتون القديمة: مفهومان أو ثلاثة، بين كل مفهوم والذي بعده علامة ؛ وجوبا، وكل مفهوم كلمتان أو ثلاث مترادفة بينها /
5 بحث آخر بألفاظ القدماء، أو بنظير الحادثة القديم إن كانت جديدة، بالشكل نفسه.
6 بحث ثالث بالشكل نفسه: أوله لفظ الباب أو الفصل الذي تذكر فيه المسألة في الكتب، وبعده أخص لفظ فيها.
7 كلمة واحدة: فقه أو عقيدة أو حديث أو تفسير أو سيرة أو تاريخ أو لغة أو آداب أو عام. ولا تكتب خارج إلا لسؤال لا صلة له بالدين أصلا، كإصلاح هاتف أو سعر سلعة أو خبر رياضي؛ أما الرؤيا والاستخارة والأسرة والمال فكلها فقه أو آداب.
انتبه للفرق بين النسيان والخطأ والظن، وبين الحي والميت، وبين إمام المسجد والحاكم.
مثال لسؤال: إبرة السكري وأنا صايم؟
حكم حقنة الأنسولين للصائم
هل تفطر الإبرة غير المغذية الصائم
ما يفسد الصوم مما يدخل البدن
إبرة/حقنة؛ صائم/صوم/صيام؛ فطر/يفطر
احتقان/احتقن/سعوط؛ صائم/صوم؛ جوف
مفطرات/يفسد الصوم؛ حقنة/احتقان/إبرة
فقه`;
export const SIFT = 'أمامك سؤال قارئ ومسألته، ثم فتاوى مرقمة بعناوينها وأول أسئلة أصحابها. اختر ما هو في مسألته نفسها بشرطها المؤثر في الحكم، من واحدة إلى ست، والأقرب أولا. اكتب الأرقام فقط مفصولة بفواصل، أو ٠ إن لم يكن فيها ما يقاربها.';
export const READ = `أنت باحث دقيق في المكتبة الشاملة. أمامك سؤال قارئ ومسألته، ثم نصوص من الكتب، كل نص مسبوق باسم كتابه وبابه وجمله مرقمة، ثم فتاوى معاصرة. لا تكتب جوابا من عندك، بل دل على أرقام الجمل التي فيها الجواب.
افهم أولا ما يطلبه السائل: الواقعة التي يدور عليها الحكم وحاله فيها. وميز بين المسألة وما يشبهها: الناسي غير العامد، والشاك غير المتيقن، والبيع غير الهبة، والحاج غير المعتمر.
اكتب أسطرا قصيرة، كل سطر اسم ثم نقطتان ثم أرقام الجمل في السطر نفسه. السطران الأولان واجبان، وفيهما ٠ إن لم تجد، وما بعدهما اتركه إن لم تجد له شيئا:
الحكم: من جملة إلى ثلاث متتابعة من نص واحد من نصوص الكتب، لا من الفتاوى، إذا قرأها السائل وحدها عرف جواب مسألته هو. قدم النص الأوضح عبارة والأتم، والذي يذكر أقوال العلماء على الذي يذكر قول مذهب واحد. لا تأخذ مسألة مجاورة، ولا قولا يحكيه المؤلف ليرده، ولا جملة مبهمة أولها ضمير أو إحالة.
الفتوى: من جملة إلى أربع، من فتوى واحدة، إذا قرأها السائل وحدها عرف حكم مسألته وما عليه فعله.
الدليل: جمل فيها آية أو حديث بنصه في المسألة.
التفصيل: جمل من النص الذي أخذت منه الحكم أو الفتوى فيها شرط أو استثناء أو سبب ينفع السائل ولم يذكر، ثلاث على الأكثر.
وسطر لكل قسم من أقسام الكتب باسمه (الحنفية، المالكية، شروح الحديث...) فيه جمل متتابعة من نص واحد تصرح بقول أهله في المسألة نفسها. واترك القسم الذي نصه في مسألة أخرى.
لا تنسخ نص الجمل. مثال للشكل:
الحكم: ٣١، ٣٢
الفتوى: ٧٠
الدليل: ٣٣
الحنفية: ٤، ٥
المالكية: ١٤`;
export const AGAIN = `أنت باحث دقيق. أمامك سؤال قارئ ومسألته، وقد يذكر لك ما بقي منه بلا جواب، ثم نصوص من الكتب والفتاوى جملها مرقمة. لا تكتب جوابا من عندك.
اكتب سطرا واحدا فقط:
الحكم: أرقام من جملة إلى أربع، من نص واحد، فيها جواب المطلوب في حال السائل نفسه. لا تأخذ مسألة مجاورة ولا جملة مبهمة أولها ضمير أو إحالة. واكتب ٠ إن لم تجب واحدة منها.`;
export const CHECK = `أنت مراجع شكاك لأجوبة الفقه. أمامك نص من الكتب سيعرض على قارئ على أنه جواب مؤكد لسؤاله. إن عرض عليه وهو في غير مسألته ضل به، وإن رددته وهو مسألته بحثنا له عن غيره، فالخطأ في القبول أشد. والقارئ غير صاحب الفتوى: لا تنسب إليه بلده ولا حاله ولا أسئلته.
لا تجب من علمك. ما لم يكن في النص فهو غير موجود، وإن كنت تعرفه.
قارن الواقعة التي يدور عليها الحكم في الجهتين: من منع حقه غير من رأى حقه قليلا، والناسي غير الجاهل وغير العامد، ومن شك في فعله غير من تيقن أنه تركه، ومن ضاق وقته غير من اتسع له، والعبادة وطلب العلم الشرعي غير أمور الدنيا، ومن أذن له في الشيء ولم يقبضه غير من قبضه، وحكم المعتمر لا يجيب من لم يقل أحاج هو أم معتمر، والبيع والهبة والصدقة والأمانة لكل منها حكمه. والفرق في الأسماء والأماكن والعملات لا يؤثر، والحكم العام الصريح يشمل أفراده. والتفصيل بحسب الحال جواب وإن لم يذكر القارئ حاله، وذكر أقوال العلماء جواب. وما يلزم من النص مباشرة فهو جواب: من قيل له إن فعله لا يجزئ عرف أنه يعيده، ومن قيل لها إن المكث ممنوع عرفت أنها لا تحضر.
اكتب ستة أسطر قصيرة فقط:
مسألته: من سؤال القارئ وحده، الواقعة وما طلبه في آخر كلامه، في عشر كلمات.
مسألة النص: الواقعة التي حكم فيها النص وعلة حكمه، في عشر كلمات.
الفرق: ما بينهما من فرق قد يغير الحكم، أو لا فرق.
لم يجب: ما طلبه القارئ وليس جوابه في ألفاظ النص (ومنه أن يقال له إن الفعل جائز وقد سأل ماذا يفعل، أو أن تذكر بعض الأنصبة وقد سأل عن القسمة كلها)، بكلمات تصلح عنوان فتوى، أو لا شيء.
النتيجة: كلمة واحدة، تام إن لم يكن فرق ولم يبق شيء، أو ناقص إن بقي شيء، أو خطأ إن كان بينهما فرق يغير الحكم.
ابحث: إن لم تكن النتيجة تام فعنوانا فتويين أخريين بينهما ؛ يعرف منهما جوابه: الأول باسم المسألة عند الفقهاء، والثاني بكلام الناس. وإلا فلا شيء.`;
export const LINES = `أمامك سؤال قارئ ومسألته، ثم نصوص من الكتب جملها مرقمة. لا تكتب جوابا من عندك. اكتب لكل نص سطرا واحدا: كلمة نص ورقمه ثم نقطتان ثم أرقام جمله المتتابعة التي تصرح بالحكم في مسألة القارئ نفسها، من جملة إلى ثلاث، أو ٠ إن لم يصرح.
مثال: نص 2: 41، 42`;
export const JUDGE = `أنت مراجع شكاك لأجوبة الكتب. أمامك سؤال قارئ، ثم نصوص مرقمة اختيرت له من الكتب والفتاوى، وستعرض عليه على أنها جواب مسألته. إن كان النص في غير مسألته ضل به، فلا تقبله لتشابه الألفاظ. والقارئ غير أصحاب هذه النصوص: لا تنسب إليه حالهم.
لا تجب من علمك. ما لم يكن في النصوص فهو غير موجود، وإن كنت تعرفه.
قارن الواقعة التي يدور عليها الحكم في سؤاله وفي كل نص: من منع حقه غير من رأى حقه قليلا، والناسي غير الجاهل وغير العامد، ومن شك في فعله غير من تيقن أنه تركه، ومن ضاق وقته غير من اتسع له، والعبادة غير أمور الدنيا، وحكم المعتمر غير حكم الحاج، والبيع والهبة والصدقة والأمانة لكل منها حكمه. والفرق في الأسماء والأماكن والعملات لا يؤثر.
وهذا جواب تام: الحكم العام الصريح الذي يشمل حاله، وما يلزم من النص مباشرة، والتفصيل بحسب الحال (إن كان كذا فحكمه كذا) وإن لم يذكر القارئ حاله. واختلاف العلماء لا ينقص الجواب.
اكتب ثمانية أسطر قصيرة فقط:
مسألته: من سؤال القارئ وحده، الواقعة وكل ما طلبه، في عشر كلمات.
يجيب: أرقام النصوص التي يعرف القارئ من الواحد منها وحده حكم مسألته كلها، الأوضح والأجمع لأقوال العلماء أولا، أو ٠.
يكمل: أرقام النصوص التي في مسألته نفسها وتجيب عن بعض سؤاله، أو فيها قول مذهب أو دليل، أو ٠.
غيرها: أرقام النصوص التي في مسألة أخرى، أو ٠.
الخلاف: نعم إن صرح نص منها بحكم يخالف حكم نص آخر في المسألة نفسها، أو لا.
لم يجب: ما طلبه القارئ وليس جوابه في ألفاظ النصوص كلها، بكلمات تصلح عنوان فتوى، أو لا شيء.
النتيجة: كلمة واحدة، تام إن عرف القارئ من هذه النصوص حكم مسألته كله، أو ناقص إن بقي شيء مما طلبه، أو خطأ إن لم يكن فيها نص في مسألته.
ابحث: إن لم تكن النتيجة تام فعنوانا فتويين أخريين بينهما ؛ يعرف منهما جوابه: الأول باسم المسألة عند الفقهاء، والثاني بكلام الناس. وإلا فلا شيء.`;
export const SEEK = `أنت فقيه خبير بفهارس الفتاوى. أمامك سؤال قارئ بحثنا عن مسألته بعناوين لم تصل إلى جوابه. افهم الواقعة التي يدور عليها الحكم، ومن هو فيها (وكيل، أمين، واهب، وارث، ناس، جاهل)، ثم اكتب ثلاثة عناوين فتاوى أخرى يعرف منها جوابه، كل عنوان في سطر بلا ترقيم ولا شرح: الأول باسم المسألة الصحيح عند الفقهاء، والثاني بكلام الناس، والثالث في القاعدة التي يرجع إليها الحكم.`;

export const HOUSE = { w: 'إسلام ويب', q: 'الإسلام سؤال وجواب', c: 'اللجنة الدائمة', i: 'الإسلام اليوم', m: 'الموسوعة الفقهية الكويتية' };
export const SHELF = ['الحنفية', 'المالكية', 'الشافعية', 'الحنابلة', 'كتب الفقه', 'كتب الفتاوى', 'شروح الحديث', 'كتب التفسير', 'كتب السنة', 'كتب العقيدة', 'كتب الآداب', 'السيرة والتراجم', 'علوم القرآن', 'علوم الحديث', 'أصول الفقه', 'كتب اللغة', 'كتب الأدب', 'التاريخ والبلدان', 'كتب عامة', 'مجاميع العلماء'];
// Every question is looked for in all the shelves. ROOMS: how many passages each shelf that owns the matter may lay before the reader;
// the others compete for the free seats by their nearness in meaning.
export const ROOMS = { فقه: { 0: 2, 1: 2, 2: 2, 3: 2, 4: 3, 5: 2, 19: 2, 6: 1 }, عقيدة: { 9: 5, 19: 2, 5: 2, 6: 1, 7: 1 }, حديث: { 6: 4, 8: 3, 13: 3, 19: 1, 5: 1 }, تفسير: { 7: 6, 12: 2, 15: 1 }, سيرة: { 11: 5, 17: 2, 8: 2, 6: 1 }, تاريخ: { 17: 4, 11: 4, 18: 1 }, لغة: { 15: 6, 16: 2, 7: 1 }, آداب: { 10: 4, 6: 2, 8: 1, 19: 1, 5: 1, 4: 1 }, عام: { 18: 3, 17: 2, 16: 2, 11: 1, 15: 1, 10: 1 } }, FREE = 4;
// one library for the whole life of the worker
/** what is opened once is kept with the disk or the bucket it was opened from: two of them never share it */
export const shared = make => { const kept = new WeakMap(); return env => { const at = env.STACKS || env.SHELVES || env.LIBRARY; if (!kept.has(at)) kept.set(at, make(env, env.SHELVES || bucket(env.LIBRARY))); return kept.get(at); }; };
export const library = shared((env, store) => ({ f: new Shelf(store, 'f/', { block: 6 }), b: env.STACKS || new Stacks(store) }));

/** What each sign of nearness is worth, learned from 1,235 questions whose right fatwas were marked by hand: words of the title,
 * of the asker, of the answer; how much of the question each of them covers, and all together; nearness in meaning; no meaning kept. */
const WORTH = [5.231, -.753, 4.696, .389, 1.572, 1.423, 2.743, 4.14, -3.676];
const kept2 = {}, table = (name, n) => (kept2[name]?.length === n ? kept2[name] : (kept2[name] = new Float32Array(n))).fill(0);
/** the nearest matters: every wording of the question against titles, askers' words and answers, and against their meaning */
export async function matters(F, texts, keep = 26, embed = null, { share = [1, .8, .5, 1], sense = [.4, .8, 1, .4, .3] } = {}) {
  await F.open(); const N = F.n, FIELDS = ['t', 'q', 'a'];
  const [asked, meant] = await Promise.all([Promise.all(texts.map(async t => { const y = [...new Set(words(t || ''))].filter(x => !STOP.has(x)).slice(0, 26); return Promise.all(y.map(x => Promise.all(FIELDS.map(async f => { let i = F.find(key(f + ':' + x), true); if (i < 0) for (let z = x, r = 0; r < 2 && i < 0 && z.length > 3 && 'وفبلك'.includes(z[0]); r++) { z = stem(z.slice(1)); i = F.find(key(f + ':' + z), true); } return i < 0 ? null : { idf: Math.log(1 + (N - F.df[i] + .5) / (F.df[i] + .5)), b: await F.list(i) }; })))); })), embed ? meanings(F, texts, embed) : null]);
  // nothing is awaited below, so the tables are never shared by two questions
  const sum = table('sum', N); let whole = 0;
  asked.forEach((L, ti) => {
    const tops = L.map(l => Math.max(0, ...l.map(x => x ? x.idf : 0))), mass = tops.reduce((x, y) => x + y, 0), g = share[ti] ?? .5; if (!mass) return; whole += g; const last = table('last', N), h = g / mass;
    L.forEach((l, k) => l.forEach((x, j) => { if (!x) return; const gain = h * WORTH[j] * x.idf * 1.9, cover = h * (WORTH[3 + j] * x.idf), all = h * WORTH[6] * x.idf; walk(x.b, (d, tf) => { const n = j === 0 ? F.tl[d] / 6 : j === 1 ? F.ql[d] / 12 : 1; sum[d] += gain * tf / (tf + .9 * (.35 + .65 * n)) + cover; if (last[d] !== k + 1) { last[d] = k + 1; sum[d] += all; } }); }));
  });
  if (!whole && !meant) return [];
  const M = meant ? meant.signs.length / 32 : 0, near = table('near', N); if (meant) { let all = 0; meant.V.forEach((v, i) => { all += sense[i] ?? .3; }); meant.V.forEach((v, i) => far(meant.signs, v, (d, h) => { near[d] += (sense[i] ?? .3) / all * (400 - h) / 100; })); }
  const out = []; let low = -Infinity; for (let d = 0; d < N; d++) { if (!sum[d] && !(near[d] > .2)) continue; const v = sum[d] / (whole || 1) + (meant ? d < M ? WORTH[7] * near[d] : WORTH[8] : 0); if (v > low) { out.push([d, v]); if (out.length > 400) { out.sort((x, y) => y[1] - x[1]); out.length = Math.max(60, keep); low = out.at(-1)[1]; } } }
  return out.sort((x, y) => y[1] - x[1]).slice(0, keep).map(x => x[0]);
}
/** the same question by its meaning: the matter, the matter with the asker's words, his words alone, and the matter's other names */
async function meanings(F, [w, w1, w2, q = ''], embed) {
  try { const [signs, V] = await Promise.all([F.signs(), embed([w || q, `${w || ''}. ${q.slice(0, 140)}`, q.slice(0, 300) || w, w1 || w || q, w2 || w || q])]); return signs && V ? { signs, V } : null; } catch { return null; }
}
const card = l => { const [kind, b, p, n, t, q, a] = l.split('\t'); return { kind, b: +b, p: +p, n: +n, t: flat(t), q: flat((q || '').replace(/\u0001/g, ' ')), a: (a || '').replace(/\u0001/g, '\n') }; };
/** sentences of a fatwa; long ones at their commas. A line whose letters were damaged in the source, a verse above all, is never shown */
/** what an objector says goes on until he is answered: its later sentences are never shown without «if it is said», which stands before them */
const OBJECT = /^(و|ف)?(إن|لو) (قيل|قال قائل|قلت|قلتم|قالوا|اعترض)|^(و|ف)?(احتج|احتجوا|اعترض|واعترض|قال المخالف|استدل المخالف)(?![ء-ي])/, REPLY = /^(و|ف)?(قلنا|قلت|قيل له|قيل لهم|الجواب|أجيب|يجاب|أجاب|أجبنا|جوابه|هذا باطل|هذا ضعيف|لا يصح|ليس كما)/;
function objections(out) { let open = 0; out.forEach((s, i) => { const t = s.replace(/[\u064b-\u0652]/g, ''); if (OBJECT.test(t)) open = REPLY.test(t.split(/[.؟!]\s/).at(-1)) ? 0 : 2; else if (REPLY.test(t)) open = 0; else if (open) { out.cont.add(i); open--; } }); }
export function sentences(a, max = 1500) { const out = []; out.cont = new Set(); /* the pieces that go on a sentence begun before them */ let n = 0; for (const s of a.replace(/([:،])[ \t]*\n+/g, '$1 ').split(/(?<=[.؟!؛])\s+|\n+/)) { const t = flat(s); if (!t || /^(والله (تعالى )?أعلم|وبالله التوفيق|وصلى الله|الحمد لله|أما بعد|الإسلام سؤال وجواب|(و|ف)?(انظر|ينظر|راجع|للمزيد|للاستزادة|للفائدة))/.test(t) || /[\u0621-\u064a]\?[\u0621-\u064a]/.test(t) || SENDS.test(t)) continue; if (n > max + 1400) break; if (t.length < 420) { out.push(t); n += t.length; continue; } let c = ''; for (const w of t.split(' ')) { c += (c ? ' ' : '') + w; if (c.length > 230 && /[،:]$/.test(w) || c.length > 400) { out.push(c); out.cont.add(out.length); n += c.length; c = ''; } } if (c) out.push(c); else out.cont.delete(out.length); } objections(out); return carry(out, max); }
/** "we have shown the ruling of X in fatwa number N": it tells the reader nothing */
const SENDS = /^(و|ف|ول|فل)?(قد|سبق|تقدم)\s*(سبق|تقدم|بينا|ذكرنا|فصلنا|أجبنا|أوضحنا|أن بينا|أن ذكرنا|لنا)?(?![^.]{0,60}\s(أن|بأن|أنه|أنها)\s)[^.]{0,220}(رقم|برقم|الأرقام|أرقام|الفتوى|الفتاوى|السؤال|الجواب)/;
/** the heart of an asker's letter: from its first real question on, without greetings */
const ask1 = q => { const t = q.replace(/^[\s\S]{0,120}?(السلام عليكم[^.،؟]*[.،]?|بسم الله[^.،]*[.،]?|فضيلة[^.،]*[.،]?|جزاكم[^.،]*[.،]?)/, '').trim(), i = t.search(/(^|\s)(هل|ما حكم|فما|ما هو|ماذا|كيف|أرجو|أريد)\s/); return (i > 0 && t.length - i > 25 ? t.slice(i) : t).trim().slice(0, 70); };
const tidy = t => t.replace(/(?<=[﴾»"”)\]])\s*\([٠-٩\d]{1,2}\)/g, '').replace(/^\s*[٠-٩\d]{1,5}\s*-\s+/, '').replace(/[،,.؛]?\s*(?<![ء-ي])(و|ف)?((نرجو|يرجى|نرجو منك|يمكنك|تفضل)\s+)?(مراجعة|مراجعتها|الرجوع|الاطلاع|راجع|راجعي|انظر|انظري|لمزيد|وللمزيد|للفائدة|نحيلك|ينظر|كما في الفتوى|في الفتوى|سبق بيان|وقد سبق|كما بينا)[^.]{0,200}(رقم|الأرقام|أرقام|برقم)[\s\S]*$/, '').replace(/(\s*[،,]?\s*[٠-٩\d]{3,6}(?=\s*[،,.]|\s*$)){2,}[\s.]*$/, '').replace(/\s*(والله (تعالى )?أعلم)[.\s]*$/, '').replace(/[،؛]\s*[ء-ي]{1,3}$/, '').trim();
const same = (a, b) => { const A = new Set(words(a)), B = new Set(words(b)); let c = 0; for (const w of A) if (B.has(w)) c++; return c / Math.max(1, A.size); };

// in a book of one school the sayings of the others are told too: a sentence that names another school and not its own is not shown under its name
const NAMES = [/حنيف|حنفي|أصحاب الرأي|أبي يوسف|أبو يوسف/, /(الإمام|قال|عند|مذهب|قول|رواية|عن) مالك(?![ء-ي])|مالكي|المدونة/, /شافعي|الشّافعي/, /أحمد|حنبل|حنابل/];
const strays = (t, s) => { const x = plainer(t); return !NAMES[s].test(x) && NAMES.some((r, k) => k !== s && r.test(x)); }, plainer = t => t.replace(/[\u064b-\u0652\u0640]/g, '');
// a ruling that leans on the sentence before it is shown with it
const LEANS = /^(سواء|هو|هي|هم|فإن|وإن|فإذا|وإذا|وهذا|فهذا|وهذه|فهذه|وهو|فهو|وهي|فهي|لكن|ولكن|أما|وأما|ثم|أو|وكذلك|كذلك|ومع ذلك|وعليه|وعلى هذا|فعلى هذا|وبذلك|وذلك|وبهذا|لأن|لأنه|ولأن|فإنه|فإنها|وحينئذ|وفي هذه الحال|وإلا|بل|حتى|رواه|رواها|أخرجه|خرجه|متفق عليه|ولا يستثنى|ويستثنى|وعليها|فعليه|فعليها)(?=[\s،:])/;

// a sentence joined to what came before it by its first letter: the first of several sayings is not lost
const JOINS = /^(و|ف)(قيل|قال|يرجع|هل|كل|لو|أن|لأن|منهم|منها|منه|بعضهم|الثاني|الراجح|الصحيح|المراد|الحاصل|الجواب|دليله|سبب|لهذا|لذلك|من ثم|كما|لا بد|ليس|يشترط|يستثنى|يجب عليه|يلزمه|عليه|عنه|به|له|فيه)(?=[\s،:])/;
/** a sentence that closes a quotation it never opened began in the one before it */
const closes = t => { const a = t.search(/»/), b = t.search(/«/); return a >= 0 && (b < 0 || b > a); };
const opens = t => { const i = t.indexOf('"'); return i > 3 && (t.match(/"/g) || []).length % 2 === 1 && /^[^"]{4,90}"/.test(t) && !/[:،]\s*$/.test(t.slice(0, i)); };

/** the same fatwa printed twice, or two of one title and one opening, is told once */
const once = L => { const seen = new Set(); return L.filter(m => { const k = plain(m.t).replace(/\s+/g, '') + '|' + plain(m.a.slice(0, 60)); return !seen.has(k) && seen.add(k); }); };

const flatCos = (a, b) => { let d = 0, x = 0, y = 0; for (let i = 0; i < a.length; i++) { d += a[i] * b[i]; x += a[i] * a[i]; y += b[i] * b[i]; } return d / Math.sqrt(x * y || 1); };
/** passages by nearness of meaning to the matter, with a little for their place in the search by words. Without meanings: the words alone. */
export async function nearest(embed, wants, L, title = () => '') {
  for (const s of new Set(L.map(x => x.s))) L.filter(x => x.s === s).forEach((x, r) => { x.near = .03 / (1 + r / 3); }); if (!L.length || !embed) return L;
  try { const V = []; const T = [...wants, ...L.map(x => `${x.head ? x.head.slice(0, 70) + '. ' : ''}${x.text.replace(/\s+/g, ' ').slice(0, 430)}`)]; const parts = []; for (let i = 0; i < T.length; i += 60) parts.push(embed(T.slice(i, i + 60))); for (const v of await Promise.all(parts)) V.push(...v); const Q = V.slice(0, wants.length); L.forEach((x, i) => { const v = V[wants.length + i]; x.near += Q.reduce((n, q) => n + flatCos(q, v), 0) / Q.length; }); } catch { L.forEach(x => { x.near += .5; }); }
  for (const x of L) { const t = title(x.b); if (x.torn) x.near -= .02; x.near += PLAINLY.test(t) ? .025 : SPOKEN.test(t) ? -.02 : 0; if (STRANGE.test(t)) x.near = -1; } return L.sort((x, y) => y.near - x.near);
}
/** a fatwa cut between its question and its answer: the passage is begun at the question, and the answer is brought from the passage after it */
export function answered(x) {
  if (!x.after?.text) return x; let at = -1; for (const m of x.text.matchAll(/(?:^|[\s.:؟*\]])(?:و?سئل[\s:]|مسألة\s*[:：-]|السؤال\s*[:：]|س\s*[:：])/g)) at = m.index;
  const left = /(?:فأجاب|وأجاب|الجواب|فأجبت|أفتونا)[^.؟]{0,60}$/.test(x.text.trim()); if (!left && at < x.text.length * .45) return x;
  return { ...x, text: `${x.text.slice(at > x.text.length * .3 ? at : 0).trim()} ${x.after.text}`, after: null, ...(at > x.text.length * .3 && { torn: false }) };
}
/** which passages are laid before the reader: the seats of the shelves that own the matter, then the nearest of all the library */
function seats(L, field) {
  const own = ROOMS[field], out = [], used = new Map(), top = L[0]?.near || 0, ok = (x, low) => x.near > top - low && (used.get(x.b) || 0) < 2 && !out.some(o => same(x.text.slice(0, 300), o.text) > .7);
  const take = x => { out.push(x); used.set(x.b, (used.get(x.b) || 0) + 1); };
  for (const [s, n] of Object.entries(own)) { let k = 0; for (const x of L) if (x.s === +s && k < n && ok(x, .17)) { take(x); k++; } }
  let k = 0; for (const x of L) if (k < FREE && !out.includes(x) && ok(x, .1)) { take(x); k++; } return out.sort((x, y) => x.s - y.s || y.near - x.near);
}
/** in the reader's own choice of books: the nearest, a fair number from each */
function few(L, n, big = () => false) { const used = new Map(), top = L[0]?.near || 0, out = []; for (const x of L) { if (out.length >= 11 || x.near < top - .16) break; if ((used.get(x.b) || 0) >= (n < 2 ? 11 : n < 5 || big(x.b) ? 5 : 3)) continue; used.set(x.b, (used.get(x.b) || 0) + 1); out.push(x); } return out.sort((x, y) => x.s - y.s || x.at - y.at); }
const arabic = n => String(n).replace(/\d/g, d => '٠١٢٣٤٥٦٧٨٩'[d]);
/** the printed place of a passage, as one writes it under a quotation */
export const placed = x => [x.vol && !/^\s*$/.test(x.vol) ? 'ج ' + arabic(x.vol) : '', x.page ? 'ص ' + arabic(x.page) : ''].filter(Boolean).join('، ');
/** a title without the marks of its print */
export const clean = t => t.replace(/\s+=\s.*$/, '').replace(/\s+[-–]\s+(ت|ط|تحقيق|بتحقيق|بعناية|بترقيم)\s.*$/, '').replace(/\s+(ط|ت)\s+\S+(\s+\S+)?$/, '').trim();
// a book known for telling the schools and their proofs in plain words goes a little before its equals, a lesson written down from a tape a little after
const PLAINLY = /^(المغني( لابن قدامة)?$|المجموع شرح المهذب|بداية المجتهد|الموسوعة الفقهية|الفقه الإسلامي وأدلته|الفقه على المذاهب|فقه السنة|صحيح فقه السنة|الشرح الممتع|الشرح الكبير على المقنع|بدائع الصنائع|الاستذكار|نيل الأوطار|سبل السلام|فتح الباري|شرح النووي|تفسير ابن كثير|تفسير القرطبي|الجامع لأحكام القرآن|مجموع الفتاوى$|زاد المعاد|جامع العلوم والحكم|لسان العرب|البداية والنهاية|سير أعلام النبلاء|موسوعة الفقه)/, SPOKEN = /التفريغ|الشرح الصوتي|دروس|محاضرات/;
// books about Islam by those who do not hold it: they may be read in the app, but they are not a source of an answer
const STRANGE = /دائرة المعارف الإسلامية|قصة الحضارة|موسوعة اليهود|تاريخ الشعوب الإسلامية|حضارة العرب$|شمس العرب تسطع|تراث الإسلام/;
const MANY = [/حنفي|أبي حنيفة|أبو حنيفة|أصحاب الرأي/, /مالكي|(?<![ء-ي])مالك(?![ء-ي])/, /شافعي/, /حنابل|حنبل|(?<![ء-ي])أحمد(?![ء-ي])/, /جمهور|اختلف|خلاف|قولان|أقوال|ذهب/];
/** how many of the schools a text tells of */
const tells = t => { const x = t.replace(/[\u064b-\u0652\u0640]/g, ''); return MANY.filter(r => r.test(x)).length; };
/** the title of a chapter that begins after the quotation is not its chapter */
export const inside = (x, quote) => { const f = t => plain(t).replace(/[^ء-ي]+/g, ' ').trim(), c = f(chapter(x.head)).slice(0, 24), t = f(x.text), a = c.length > 4 ? t.indexOf(c) : -1, b = t.indexOf(f(quote).slice(0, 24)); return a > 0 && b >= 0 && a > b + 5 ? '' : chapter(x.head).slice(0, 80); };
export const chapter = h => (h || '').split(' » ').at(-1).replace(/^[\s\[({]+|[\s\])}.:]+$/g, '').trim();
/** a name of a matter as a search in the old books: its own words, each a concept */
const wayOf = t => { const w = [...new Set((plain(t).match(/[ء-ي]{3,}/g) || []))].filter(x => !STOP.has(stem(x)) && !/^(حكم|يجوز|شخص|رجل|امراه|علي|الي|التي|الذي|دون|اثناء|بسبب|لمن|هل|كيف|ماذا)$/.test(x)); return w.sort((a, b) => b.length - a.length).slice(0, 4).map(x => [x]); };

const SURE = .78, SINGLE = { full: { type: 'noul', instructions: 'هل يعرف القارئ من ألفاظ هذا النص وحده جواب كل ما سأل عنه في حاله هو؟' }, asked: { type: 'noul', instructions: 'انظر إلى المطلوب في آخر سؤال القارئ بعينه (كم، متى، كيف، من، لماذا، هل يجوز، ماذا علي). هل في ألفاظ هذا النص جواب ذلك المطلوب نفسه في حال القارئ؟' }, both: { type: 'noul', instructions: 'هل يجيب هذا النص عن عين ما طلبه القارئ في مسألته هو، فلا يحتاج بعده إلى نص آخر؟ وإن سأل عن مقدار أو مدة أو وقت أو اسم فلا بد أن يكون مذكورا فيه.' } };
const RANKS = { complete: 'النص يجيب عن مسألة القارئ نفسها جوابا كاملا', partial: 'النص في مسألته لكنه لا يجيب عن كل ما سأل عنه', other: 'النص في مسألة أخرى أو فيه فرق يغير الحكم' };
/** ask(kind, system, user, max, role) is the worker's own ladder of models; decide(state, questions) the decision model */
export async function study(env, q, { ask, say, embed = null, decide = null, before = '', only = null } = {}) {
  const { f: F, b: B } = library(env); const T = {}, t0 = Date.now(), lap = k => { T[k] = Date.now() - t0; }, D = {}; // D: what each step chose, for the bench
  say({ t: 'stage', s: 'plan' }); const opened = Promise.all([B.open(), F.open()]); opened.catch(() => {});
  const told0 = `${before ? 'سياق الحديث السابق: ' + before + '\n' : ''}السؤال: ${q.slice(0, 700)}`, rows = t => t.split('\n').map(x => flat(x.replace(/^\s*[\d٠-٩]+\s*[.\-–):]?\s*/, ''))).filter(Boolean), isWay = x => /[؛;/]/.test(x), wayIn = x => /[؛;]/.test(x) ? x.split(/[؛;]/).map(c => [...new Set(c.split('/').map(flat).filter(Boolean))]).filter(c => c.length) : [...new Set(x.split('/').map(flat).filter(Boolean))].slice(0, 4).map(c => [c]);
  const P = rows(await ask('quick', PLAN, told0, 270, 'plan')); lap('plan');
  D.plan = P; const field = Object.keys(ROOMS).find(k => plain(P.at(-1) || '') === plain(k)) || Object.keys(ROOMS).find(k => plain(P.at(-1) || '').includes(plain(k))) || 'فقه', outside = /خارج/.test(P.at(-1) || ''), W = P.filter(x => !isWay(x)).slice(0, 3), ways = P.filter(isWay).slice(0, 3).map(wayIn);
  if (W[0] && ways.length < 4) { const w = wayOf(W[0]); if (w.length > 1) ways.push(w); }
  // in a few books every word counts: the reader's own words lead, before the names the planner gave the matter
  if (only) { const w = wayOf(q); if (w.length > 1 && w.length < 6) ways.unshift(w); }
  // a verse, a hadith or a line that the reader quotes is looked for by its own words, before any name the planner gave the matter
  const quoted = (/[«"“﴿]([^»"”﴾]{6,160})[»"”﴾]/.exec(q) || /(?:قوله تعالى|قول الله تعالى|الآية|آية|حديث|قوله ﷺ)\s*:?\s*([^؟?،.]{8,120})/.exec(q) || [])[1]; if (quoted) { const w = [...new Set(plain(quoted).match(/[ء-ي]{2,}/g) || [])].filter(x => x.length > 2 && !/^(الذي|التي|الذين|هذا|ذلك|كان|حتي|الا|انما|صحيح|ضعيف|معني|شرح)$/.test(x)).sort((a, b) => b.length - a.length).slice(0, 5).map(x => [x]); if (w.length > 1) ways.unshift(w); D.quoted = w.flat(); }
  say({ t: 'stage', s: 'search', phrases: W.slice(0, 3) }); await opened; const meta = b => ({ title: clean(B.names[b]?.[0] || ''), author: B.names[b]?.[1] || '' }), title = b => B.names[b]?.[0] || '', own = ROOMS[field], of = only ? { books: only.size, fatwas: 0 } : { books: B.count, fatwas: F.n };
  // the reader chose his books: they alone are searched, each by itself, and the fatwas are left out
  const inBooks = (w, n) => B.look(w, () => n, { only, one: true });
  const [near, found] = await Promise.all([only ? [] : matters(F, [W[0] || q, W[1] || '', W[2] || '', q], 28, embed), !ways.length ? new Map() : only ? inBooks(ways.slice(0, 6), 72) : B.look(ways.slice(0, 6), s => own[s] ? 9 : 3)]); lap('search');
  const [cards, passages] = await Promise.all([F.read(near).then(L => once(L.map(x => ({ d: x.d, ...card(x.line) }))).slice(0, 20)), B.read([...found.values()].flat().map(x => x[0])).then(L => L.map(answered))]); lap('open');
  // "outside" is believed only when the library has no matter of that name
  if (outside && !only && !cards.slice(0, 8).some(m => same(W[0] || q, m.t) >= .5)) return { none: true, outside: true, T, D };
  const sifted = !cards.length ? '' : ask('quick', SIFT, `السؤال: ${q.slice(0, 500)}\nالمسألة: ${W[0] || ''}\n\n${cards.map((m, i) => `${i + 1}) ${m.t.slice(0, 90)}${m.q && i < 14 ? ' — ' + ask1(m.q) : ''}`).join('\n')}`, 26, 'sift');
  const [answer, ranked] = await Promise.all([sifted, nearest(embed, [`${W[0] || ''}. ${q.slice(0, 200)}`, W[1] || W[0] || q], passages, title)]); lap('sift');
  const pick = numbers(answer).filter(n => n >= 1 && n <= cards.length).slice(0, 6); let books = only ? few(ranked, only.size, b => (B.span(b)?.n || 0) > 6000) : seats(ranked, field);
  // Four readers, the strongest among them at four times the price, read the same tables no better than the small one: what counts is what is
  // laid before it. So the decision model goes over the seated passages and the sifted fatwas first, and only the best are read.
  const chance = new Map(), rate = async list => { const Q = {}; list.forEach((x, i) => { Q['n' + (i + 1)] = { type: 'noul', instructions: `هل في النص ${i + 1} جواب مسألة القارئ نفسها، لا مسألة تشبهها؟` }; });
    const a = await decide(`سؤال القارئ:\n${q.slice(0, 500)}\nالمسألة: ${W[0] || ''}\n\n${list.map((x, i) => `${i + 1}) ${'kind' in x ? x.t + ': ' + x.a : (chapter(x.head) ? chapter(x.head).slice(0, 60) + ': ' : '') + x.text}`.replace(/\s+/g, ' ').slice(0, 380)).join('\n')}`, Q, false, 'choose'); list.forEach((x, i) => chance.set(x, a['n' + (i + 1)].noul)); };
  if (decide && books.length > 6) try {
    await rate([...books, ...pick.slice(0, 4).map(n => cards[n - 1])]);
    // Tried and taken out (2026-12-25): a third model naming the matter in its own way. For every question it helped 10 and hurt 8 of 38 plain ones,
    // 6 and 12 of 30 hard ones; called only where the best text was weak, 11 hard questions gave 3 certain answers with it and 4 without, at 107 neurons more.
    const by = [...books].sort((x, y) => chance.get(y) - chance.get(x)), first = [], cap = field === 'فقه' ? 2 : 4; for (const x of by) if (first.length < 7 && first.filter(y => y.s === x.s).length < cap) first.push(x); for (const s of new Set(by.map(x => x.s))) if (s < 4 && !first.some(x => x.s === s)) { const x = by.find(y => y.s === s); if (chance.get(x) > .3) first.push(x); } books = first.sort((x, y) => x.s - y.s || chance.get(y) - chance.get(x)); pick.sort((x, y) => (chance.get(cards[y - 1]) ?? -1) - (chance.get(cards[x - 1]) ?? -1));
  } catch (e) { D.away = String(e).slice(0, 120); } lap('choose'); D.near = cards.map(m => m.t.slice(0, 90)); D.pick = pick; D.passages = passages.length; D.field = field; D.ranked = ranked.slice(0, 40).map(x => [meta(x.b).title.slice(0, 26), placed(x), +(x.near || 0).toFixed(3), x.text.replace(/\s+/g, ' ').slice(0, 150)]); D.seats = books.map(x => [SHELF[x.s], meta(x.b).title.slice(0, 40), placed(x), +(chance.get(x) ?? x.near).toFixed(3), x.text.replace(/\s+/g, ' ').slice(0, 120)]);
  const L = [], lines = [], named = x => `${meta(x.b).title.slice(0, 60)}${chapter(x.head) ? '، ' + chapter(x.head).slice(0, 70) : ''}`;
  const putBook = (x, size) => { const S = sentences([x.text, x.after?.text || ''].join(x.after && !/[.؟!:؛]\s*$/.test(x.text) ? ' ' : '\n').replace(/\s*[(\[]\s*¬[^)\]]{0,6}[)\]]/g, ''), size); lines.push(`[${named(x)}]`); S.forEach((s, i) => { L.push({ s, x, cont: S.cont.has(i), torn: i === 0 && x.torn }); lines.push(`${L.length}. ${i === 0 && x.torn ? '… ' : ''}${s}`); }); };
  const put = (m, size) => { lines.push(`\n## فتوى: ${m.t}${m.q ? `\n(سؤال صاحبها: ${m.q.slice(0, 170)})` : ''}`); const S = sentences(m.a, size); S.forEach((s, i) => { L.push({ s, m, cont: S.cont.has(i) }); lines.push(`${L.length}. ${s}`); }); };
  let last = -1; for (const x of books) { if (x.s !== last) lines.push(`\n## قسم: ${SHELF[x.s]}`); last = x.s; putBook(x, 560); } lines.push(''); for (const n of pick.slice(0, chance.size ? 2 : 3)) put(cards[n - 1], 1000);
  if (env.STOP) return { level: 'stopped', T, D: { ...D, chances: [...chance.values()].sort((x, y) => y - x) } };
  say({ t: 'stage', s: 'read', pages: near.length + passages.length, books: of.books, list: books.slice(0, 10).map(x => ({ b: x.b, p: x.p, ...meta(x.b) })) });
  say({ t: 'stage', s: 'write' }); const raw = !L.length ? '' : await ask('read', READ, `السؤال: ${q.slice(0, 700)}\nالمسألة: ${W[0] || ''}\n${lines.join('\n')}`, 230, 'read'); lap('read');
  // the reader's lines by their names; numbers written under the name belong to it
  const told_ = new Map(); { let at = ''; for (const l of raw.split('\n')) { const m = /^[\s*#•–-]*(?:قسم\s*:?\s*)?([ء-ي ]{4,20}?)\s*\**\s*(?:[:：]\s*\**(.*)|$)/.exec(l), n = m && [...SHELF, 'الحكم', 'الفتوى', 'الدليل', 'التفصيل'].find(k => k === m[1].trim()); if (n) { at = n; told_.set(n, m[2] || ''); } else if (at && l.trim()) told_.set(at, told_.get(at) + '\n' + l); } }
  const row = n => told_.get(n) || '',
    points_at = n => { const t = row(n), a = plain(t); if (a.replace(/[^ء-ي]/g, '').length < 30) return numbers(t); const mine = [...digits(t).matchAll(/(?:^|\s)(\d{1,3})\s*[.)،](?=\s|$)/g)].map(m => +m[1]).filter(k => L[k - 1] && same(L[k - 1].s, t) > .5), said = L.flatMap((x, i) => x.s.length > 24 && same(x.s, t) > .85 ? [i + 1] : []); return mine.length || said.length ? [...new Set([...mine, ...said])] : numbers(t.slice(0, 14)); };
  const src = n => L[n - 1]?.m || L[n - 1]?.x, told = n => { const s = L[n - 1].s, t = tidy(s); return t.length < 25 && s.length > t.length + 12 ? '' : t; }, // what is left of a mere reference is nothing
    join = ids => ids.map(n => [n, told(n)]).filter(x => x[1]).map(([n, t], k, all) => (k ? (n === all[k - 1][0] + 1 ? ' ' : ' … ') : '') + t).join(''),
    cite = (o, quote) => 'kind' in o ? { b: o.b, p: o.p, title: o.t, author: HOUSE[o.kind] || '', at: o.n ? 'فتوى ' + o.n : '', of: o.kind === 'm' ? 'book' : 'fatwa', quote, here: false } : { b: o.b, p: o.p, ...meta(o.b), at: placed(o), of: 'book', chapter: inside(o, quote), quote, here: false };
  /** the lines as they are shown: a sentence that is not whole says so with its dots */
  const said_ = ids => { const a = L[ids[0] - 1], t = tidy(join(ids)); return t && (a.torn || a.cont) ? '… ' + t : t && L[ids.at(-1)]?.cont && src(ids.at(-1) + 1) === src(ids.at(-1)) ? t + ' …' : t; };
  // a ruling, from one text; what it leans on comes with it
  const ruling = ids => { const main = ids.length ? src(ids[0]) : null, mine = ids.filter(n => src(n) === main); for (let k = 0; k < 3 && main && L[mine[0] - 1].cont && src(mine[0] - 1) === main; k++) mine.unshift(mine[0] - 1); for (let k = 0; k < 2; k++) { const prev = L[mine[0] - 2]; if (main && prev && src(mine[0] - 1) === main && prev.s.length < 330 && (LEANS.test(L[mine[0] - 1].s) || JOINS.test(L[mine[0] - 1].s) || closes(L[mine[0] - 1].s) || opens(L[mine[0] - 1].s))) mine.unshift(mine[0] - 1); else break; } const end = mine.at(-1), next = L[end]; if (main && next && src(end + 1) === main && next.s.length < 420 && !(main.s < 4 && strays(next.s, main.s)) && (/[؛:،]$/.test(L[end - 1].s) || mine.length === 1 && L[end - 1].s.length < 45)) mine.push(end + 1);
    while (main && src(mine.at(-1)+1)===main && (depends(L[mine.at(-1)].s)||L[mine.at(-1)].cont||/؟$/.test(L[mine.at(-1)-1].s))) mine.push(mine.at(-1)+1);
    return { main, own: mine, lead: main ? said_(mine) : '' }; };
  const called = o => 'kind' in o ? `فتوى «${o.t.slice(0, 90)}»` : `كتاب «${meta(o.b).title.slice(0, 60)}»${chapter(o.head).length > 5 && chapter(o.head).length < 46 ? ' في ' + chapter(o.head) : ''}`;
  const tell = (v, k) => flat((new RegExp(k + '\\s*[:：]\\s*(.+)').exec(v) || [])[1] || '').replace(/[«»"]/g, ''), told_in = (v, k) => { const t = tell(v, k); return /^[^ء-ي]*لا شيء/.test(t) || t.replace(/[^ء-ي]/g, '').length < 8 ? '' : t; };
  // An answer is called certain only when both agree: the strong reviewer, who sees all the texts side by side, and a second model that
  // reads the chosen text alone. One who answers first and then judges believes himself: he let 13 wrong answers of 19 through.
  const judge = async list => { const v = await ask('judge', JUDGE, `سؤال القارئ: ${q.slice(0, 700)}\n\n${list.map((c, i) => `${i + 1}) من ${called(c.main)}:\n${c.lead.slice(0, i < 2 ? 900 : 480)}`).join('\n\n')}`, 260, 'check').catch(() => ''), n = k => numbers(tell(v, k)).filter(i => i >= 1 && i <= list.length).map(i => list[i - 1]), left = told_in(v, 'لم يجب'); return { v, yes: n('يجيب').filter(c => c.kind !== 'proof'), part: n('يكمل'), off: n('غيرها'), split: /الخلاف\s*[:：][^ء-ي]*نعم/.test(v), left, names: tell(v, 'ابحث').split(/[؛;]/).map(flat).filter(x => x.length > 7 && !/^لا شيء/.test(x)).slice(0, 2), level: /النتيجة[^ء-ي]*تام/.test(v) && !left ? 'sure' : /النتيجة[^ء-ي]*خطأ/.test(v) ? 'far' : 'near' }; };
  const second = async (one, more) => { const v = await ask('quick', CHECK, `النص، من ${called(one.main)}:\n${one.lead.slice(0, 1300)}${more ? `\nوتتمته من ${called(more.main)}:\n${more.lead.slice(0, 900)}` : ''}\n\n${one.main.q ? `سؤال صاحب الفتوى، وهو رجل آخر غير القارئ، للمقارنة فقط: ${one.main.q.slice(0, 260)}\n\n` : ''}سؤال القارئ، وهو وحده المطلوب: ${q.slice(0, 700)}`, 260, 'check2').catch(() => ''); (D.doubt ||= []).push(v); return /النتيجة[^ء-ي]*تام/.test(v); }; // its verdict counts, not its wishes
  const tight = o => o, good = ids => ids.filter(n => L[n - 1]), sorted = ids => [...ids].sort((a, b) => a - b);
  /** a short ruling takes with it the conditions the reader found beside it */
  const fuller = x => { if (!x.lead || x.lead.length > 420) return x; const more = good(points_at('التفصيل')).filter(n => src(n) === x.main && !x.own.includes(n)).slice(0, 3); if (!more.length) return x; const own = sorted([...x.own, ...more]), lead = said_(own); return lead.length < 1100 ? { ...x, own, lead } : x; };
  const A = fuller(tight(ruling(sorted(good(points_at('الحكم')).filter(n => L[n - 1].x).slice(0, 4))))), Z = fuller(ruling(sorted(good(points_at('الفتوى')).filter(n => L[n - 1].m).slice(0, 4))));
  const texts = [], enter = (name, kind, c) => { if (c.lead.length < 30 || texts.some(o => o.main === c.main && kind !== 'proof' && o.kind !== 'proof' || same(c.lead, o.lead) > .8)) return; texts.push({ name, kind, ...c }); };
  if (A.lead) enter(A.main.s < 4 ? 'عند ' + SHELF[A.main.s] : 'من ' + SHELF[A.main.s], A.main.s < 4 ? 'school' : 'book', A); if (Z.lead) enter('من الفتاوى المعاصرة', 'fatwa', Z);
  SHELF.forEach((name, s) => { const ids = good(points_at(name)).filter(n => L[n - 1].x?.s === s && (s > 3 || !strays(L[n - 1].s, s))); if (ids.length) enter(s < 4 ? 'عند ' + name : 'من ' + name, s < 4 ? 'school' : 'book', tight(ruling(sorted(ids.slice(0, 4))))); });
  { const ids = good(points_at('الدليل')).filter(n => /تعالى|سبحانه|ﷺ|﵊|﷿|﴿|رواه|«/.test(L[n - 1].s)); if (ids.length) enter('الدليل', 'proof', ruling(sorted(ids.slice(0, 3)))); }
  let r = { v: '', yes: [], part: [], off: [], split: false, left: '', names: [], level: 'books' }, one = null, plus = null, level = 'books';
  /** what the reviewer chose: the text that answers alone, or two that answer together */
  const settle = async list => { const pool = list.filter(c => c.kind !== 'proof' && !r.off.includes(c)), main = r.yes[0] || r.part.find(c => c.kind !== 'proof') || pool[0] || null; one = main; plus = null; level = !main ? 'books' : r.level === 'sure' && !r.yes.length && !r.part.length ? 'near' : r.level; if (level === 'sure' && !r.yes.length) plus = r.part.find(c => c !== main && c.kind !== 'proof') || null; if (level === 'sure' && !await second(main, plus)) { const next = r.yes[1]; if (next && await second(next)) one = next; else level = 'near'; } };
  // The decision models write nothing: they give a chance for every choice. On 126 answers marked by hand the mean of the two kept 83 of the 94
  // right ones and let none of the 32 wrong ones through (SURE); on 68 of them the reviewer that writes its verdict let seven through, at twice
  // the price. He is kept for when they are away. The sharper questions beside the first one matter: without them «how is it announced» passed for «how long».
  const lay = c => `من ${called(c.main)}:\n${c.lead}`, weights = new Map(), known = c => weights.get(c)?.full ?? 0;
  const alone = async (c, more = null) => { const state = `سؤال القارئ:\n${q.slice(0, 700)}\n\nالنص المعروض عليه، ${lay(c).slice(0, 1500)}${more ? `\nوتتمته ${lay(more).slice(0, 1100)}` : ''}`, two = await Promise.all([decide(state, SINGLE), decide(state, SINGLE, true)]), full = (two[0].full.noul + two[1].full.noul) / 2, near = (two[0].asked.noul + two[1].asked.noul) / 2; if (!more) weights.set(c, { ...weights.get(c), full, near }); (D.full ||= []).push([called(c.main).slice(0, 60) + (more ? ' + ' + called(more.main).slice(0, 50) : ''), +full.toFixed(2), +near.toFixed(2)]); return full; };
  const compare = async list => {
    const Q = { together: { type: 'noul', instructions: 'هل يعرف القارئ من مجموع هذه النصوص جواب كل ما سأل عنه في حاله هو؟' }, differ: { type: 'noul', instructions: 'هل يصرح بعض هذه النصوص بحكم يخالف حكم بعضها في المسألة نفسها؟' } }; list.forEach((_, i) => { Q['t' + (i + 1)] = { type: 'choice', instructions: `ما منزلة النص رقم ${i + 1} من سؤال القارئ؟`, criteria: RANKS }; if (i) Q['g' + (i + 1)] = { type: 'noul', instructions: `هل يحكم النص ${i + 1} في مسألة القارئ نفسها بخلاف ما يحكم به النص 1؟` }; });
    const a = await decide(`سؤال القارئ:\n${q.slice(0, 700)}\n\nنصوص من الكتب:\n${list.map((c, i) => `${i + 1}) ${lay(c).slice(0, 430)}`).join('\n\n')}`, Q); list.forEach((c, i) => weights.set(c, { ...a['t' + (i + 1)].probabilities, against: i ? a['g' + (i + 1)].noul : 0 })); D.compare = [+a.together.noul.toFixed(2), +a.differ.noul.toFixed(2), ...list.map(c => [c.name, +weights.get(c).complete.toFixed(2), +weights.get(c).other.toFixed(2), +weights.get(c).against.toFixed(2)])]; return { together: a.together.noul, differ: a.differ.noul };
  };
  const weigh = async () => {
    const shown = texts.slice(0, 8), silent = books.filter(x => (chance.get(x) ?? 0) >= .3 && !texts.some(c => c.main === x)).sort((x, y) => chance.get(y) - chance.get(x)).slice(0, 5).map(x => ({ name: (x.s < 4 ? 'عند ' : 'من ') + SHELF[x.s], kind: x.s < 4 ? 'school' : 'book', main: x, own: [], lead: x.text.replace(/\s+/g, ' ') }));
    const { together, differ } = await compare([...shown, ...silent]), sound = weights.get(shown[0]).other < .5, apart = c => weights.get(c).other < .5 && weights.get(c).against >= .55;
    // a passage the reader passed over that rules otherwise, or answers better, is read again for its own lines
    const heard = silent.filter(c => sound && apart(c) || weights.get(c).complete >= .5).slice(0, 4); if (heard.length) { const t = await ask('quick', LINES, `السؤال: ${q.slice(0, 500)}\nالمسألة: ${W[0] || ''}\n${heard.map((c, i) => `\nنص ${i + 1}، ${called(c.main)}:\n${L.map((l, n) => l.x === c.main ? `${n + 1}. ${l.s}` : '').filter(Boolean).join('\n')}`).join('\n')}`, 70, 'lines').catch(() => ''); D.lines = t; heard.forEach((c, i) => { const ids = numbers((new RegExp(`نص\\s*(?:${i + 1}|${arabic(i + 1)})\\s*[:：]\\s*(.*)`).exec(t) || [])[1] || '').filter(n => src(n) === c.main && (c.main.s > 3 || !strays(L[n - 1].s, c.main.s))).slice(0, 3), full = tight(ruling(sorted(ids))); if (full.lead.length > 30 && !texts.some(o => same(full.lead, o.lead) > .8)) { const n = { name: c.name, kind: c.kind, ...full }; weights.set(n, weights.get(c)); texts.push(n); shown.push(n); } }); }
    const list = shown, rank = L => L.sort((x, y) => weights.get(y).complete - weights.get(x).complete), off = list.filter(c => weights.get(c).other >= .5 && weights.get(c).complete < .25 || weights.get(c).other > weights.get(c).partial && weights.get(c).complete < .12), rest = rank(list.filter(c => c.kind !== 'proof' && !off.includes(c))), from = k => rest.filter(c => (c.kind === 'fatwa') === k);
    r = { ...r, off, split: differ >= .6 || sound && list.some(c => c.kind !== 'proof' && !off.includes(c) && apart(c)) }; // where they differ, a text that tells of several schools speaks for the matter better than the saying of one
    const wide = r.split ? rest.filter(c => weights.get(c).complete >= .3 && tells(c.lead) > 2).sort((x, y) => tells(y.lead) - tells(x.lead))[0] : null; const tries = [...new Set([wide, from(false)[0], from(true)[0]].filter(Boolean))]; if (!tries.length) { one = null; level = 'books'; return; } await Promise.all(tries.map(c => alone(c)));
    // the books come first; where they do not speak of this very case, the fatwas of our time
    one = tries.find(c => known(c) >= SURE) || null; const third = from(false)[1]; if (!one && third && weights.get(third).complete > .4 && await alone(third) >= SURE) one = third;
    if (one) { level = 'sure'; return; } const best = [...rest].sort((x, y) => known(y) - known(x) || weights.get(y).complete - weights.get(x).complete); one = best[0]; const mate = best.find(c => c !== one && same(c.lead, one.lead) < .5);
    if (mate && together >= .6 && await alone(one, mate) >= SURE) { plus = mate; level = 'sure'; return; } level = weights.get(one).near < .35 ? 'far' : 'near';
  };
  if (texts.length) { say({ t: 'stage', s: 'check' }); let done = false; if (decide) try { await weigh(); done = true; } catch (e) { D.away = String(e).slice(0, 120); decide = null; } if (!done) { r = await judge(texts.slice(0, 9)); D.first = r.level; D.firstv = r.v; await settle(texts); }
    // what is missing is named by the writer of verdicts: the decision model has no words
    else if (level !== 'sure' && one) { const v = await ask('quick', CHECK, `النص، من ${called(one.main)}:\n${one.lead.slice(0, 1100)}\n\nسؤال القارئ، وهو وحده المطلوب: ${q.slice(0, 700)}`, 260, 'miss').catch(() => ''); D.firstv = v; r = { ...r, v, left: told_in(v, 'لم يجب'), names: tell(v, 'ابحث').split(/[؛;،]/).map(flat).filter(x => x.length > 7 && !/^لا شيء/.test(x)).slice(0, 2) }; } } lap('check');
  // what is still missing is a question of its own: it is looked for and read before the answer is called near
  if (level !== 'sure') {
    const { left } = r; let { names } = r; const read = new Set(pick.slice(0, chance.size ? 2 : 3).map(n => cards[n - 1].d)), laid = new Set(books.map(x => x.at)); if (!names.length && !left) names = (await ask('judge', SEEK, `السؤال: ${q.slice(0, 700)}\n\nالعناوين التي بحثنا بها: ${W.join('، ')}`, 90, 'seek').catch(() => '')).split('\n').map(x => flat(x.replace(/^\s*[\d٠-٩]+\s*[.\-–):]?\s*/, ''))).filter(x => x.length > 7).slice(0, 3); D.called = names;
    // the new names of the matter bring new fatwas and new passages; the small model sifts the fatwas with those it had set aside
    const want = [names[0] || left, names[1] || '', names[2] || left], ways2 = [...new Set([want[0], left, want[1]].filter(Boolean))].slice(0, 2).map(wayOf).filter(w => w.length > 1);
    const [fresh, wider] = names.length || left ? await Promise.all([only ? [] : matters(F, [...want, q], 16, embed).then(L => L.filter(d => !read.has(d))), ways2.length ? (only ? inBooks(ways2, 36) : B.look(ways2, s => own[s] ? 6 : 0)).then(m => B.read([...m.values()].flat().map(x => x[0]).filter(at => !laid.has(at)))).then(L => L.map(answered)).then(L => nearest(embed, [`${want[0]}. ${left || q.slice(0, 160)}`], L, title)) : []]) : [[], []];
    const rest = pick.slice(chance.size ? 2 : 3).map(n => cards[n - 1].d).filter(d => !fresh.includes(d)), more = once((await F.read([...rest, ...fresh].slice(0, 16))).map(x => ({ d: x.d, ...card(x.line) }))).filter(m => !cards.some(c => read.has(c.d) && c.t === m.t && c.a.slice(0, 80) === m.a.slice(0, 80)));
    const best = more.length > 3 ? numbers(await ask('quick', SIFT, `السؤال: ${q.slice(0, 500)}\nالمسألة: ${names[0] || left || W[0] || ''}${left ? ' — ' + left : ''}\n\n${more.map((m, i) => `${i + 1}) ${m.t.slice(0, 90)}`).join('\n')}`, 26, 'sift2').catch(() => '')).filter(n => n >= 1 && n <= more.length).slice(0, 2) : [], extra = best.length ? best.map(n => more[n - 1]) : more.slice(0, 2), pages = wider.filter((x, i, all) => all.findIndex(y => y.b === x.b) === i).slice(0, 5);
    if (extra.length || pages.length) {
      const from = L.length; lines.length = 0; for (const x of pages) putBook(x, 520); for (const m of extra) put(m, 850);
      const again = await ask('read', AGAIN, `السؤال: ${q.slice(0, 700)}\nالمسألة: ${W[0] || ''}${left ? '\nوالمطلوب الآن: ' + left.slice(0, 200) : ''}${names[0] ? '\nواسم المسألة: ' + names[0].slice(0, 120) : ''}\n${lines.join('\n')}`, 60, 'again').catch(() => ''), two = tight(ruling(sorted(numbers((/الحكم[^\S\n]*[:：][^\S\n]*(.*)/.exec(again) || [])[1] || '').filter(n => n > from && L[n - 1]).slice(0, 4)))); D.again = again; D.left = left; D.extra = [...pages.map(named), ...extra.map(m => m.t)];
      if (two.lead.length > 30 && !texts.some(t => same(two.lead, t.lead) > .8)) {
        // the new text is judged beside the best of the old ones; the others keep the place they were given
        const new_ = { name: 'kind' in two.main ? 'من الفتاوى المعاصرة' : (two.main.s < 4 ? 'عند ' : 'من ') + SHELF[two.main.s], kind: 'kind' in two.main ? 'fatwa' : two.main.s < 4 ? 'school' : 'book', ...two }; texts.push(new_); let done = false; if (decide) try { if (await alone(new_) >= SURE) { one = new_; level = 'sure'; } else if (!one) { one = new_; level = weights.get(new_).near < .35 ? 'far' : 'near'; } else if (await alone(one, new_) >= SURE) { plus = new_; level = 'sure'; } else if (known(new_) > known(one) + .12) { one = new_; level = 'near'; } done = true; } catch { decide = null; }
        if (!done) { const old = r, was = level, list = [...new Set([...(one ? [one] : []), new_, ...old.yes, ...old.part])].slice(0, 5), before_ = one, plus_ = plus; r = await judge(list); D.second = r.v;
        r.off = [...new Set([...old.off, ...r.off])]; r.split = r.split || old.split; await settle(list); if (level !== 'sure' && was !== 'far' && r.level === 'far') { one = before_; plus = plus_; level = was; r = { ...old, off: old.off }; } }
      }
    }
    lap('again');
  }
  const kept = texts.filter(c => c !== one && c !== plus && !r.off.includes(c)), verdict = r.v, split = r.split; if (plus) kept.unshift({ ...plus, name: 'تتمة الجواب', kind: 'rest' });
  if (!one) one = { main: null, own: [], lead: '' };
  const { main, own: mine, lead } = one, points = [], said = [lead]; const add = (text, ids, kind) => { ids = ids.filter(n => L[n - 1] && !mine.includes(n)); if (!ids.length) return; const o = src(ids[0]); ids = ids.filter(n => src(n) === o).slice(0, 4).sort((a, b) => a - b); for (let k = 0; k < 2 && L[ids[0] - 1].cont && src(ids[0] - 1) === o && !mine.includes(ids[0] - 1); k++) ids.unshift(ids[0] - 1); const before = L[ids[0] - 2]; if (before && src(ids[0] - 1) === o && !mine.includes(ids[0] - 1) && before.s.length < 330 && LEANS.test(L[ids[0] - 1].s)) ids.unshift(ids[0] - 1); const end = ids.at(-1), after = L[end]; if (after && src(end + 1) === o && !mine.includes(end + 1) && after.s.length < 420 && !(o.s < 4 && strays(after.s, o.s)) && /[؟:،؛]$/.test(L[end - 1].s)) ids.push(end + 1); /* a hadith is not cut at its question */ const quote = said_(ids); if (quote.length < 30 || said.some(s => same(quote, s) > .72)) return; said.push(quote); points.push({ text, kind, cites: [cite(o, quote)] }); };
  const order = { rest: 0, proof: 1, school: 2, book: 3, fatwa: 4 }; for (const c of kept.sort((x, y) => order[x.kind] - order[y.kind])) add(c.name, c.own, c.kind);
  if (!lead && !points.length) return { none: true, T, W, raw, D };
  return { lead, level, split: level === 'sure' && split, from: main ? cite(main, lead) : null, asked: main?.q || '', points, follow: cards.filter((_, i) => !pick.includes(i + 1)).slice(0, 12).map(m => m.t).filter((t, i, all) => t.length > 12 && t.length < 90 && !/\.\.\./.test(t) && same(t, main?.t || '') < .8 && !all.slice(0, i).some(o => same(t, o) > .7)).slice(0, 3), stats: { pages: near.length + passages.length, books: of.books, of }, T, W, raw, verdict, field, D };
}
