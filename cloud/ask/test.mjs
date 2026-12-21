// node --test cloud/ask/test.mjs
import assert from 'node:assert/strict';
import test from 'node:test';
import { compactSource, core, fold, gist, locate, merge, passages, tidy } from './text.mjs';
import { readAnswer, readCite, readMended, readPlan, readVerdicts, readWeights } from './think.mjs';
import { answer, handle, pageWindow, polish, school } from './worker.mjs';
import { kindOf } from './shamela.mjs';

test('release headers identify deployment without invalidating existing answers', async () => {
  const r = await handle(new Request('https://x/v1/ask'), {}, { waitUntil() {} });
  assert.equal(r.status, 200);
  assert.equal(r.headers.get('X-Waqti-Version'), '2.5.0');
  assert.equal((await r.json()).version, 11);
});
test('a near-identical passage can support more than one point', () => {
  const quote = 'كان الإمام يكتب في الصباح ويعلم تلاميذه في المساء';
  assert.equal(merge([
    { text: 'كان يصنّف الكتب صباحًا', cites: [{ b: 1, quote }] },
    { text: 'درّس طلّابه مساءً', cites: [{ b: 2, quote: quote + '.' }] }
  ]).length, 2);
});
const page = text => ({ text });
test('a quotation is found whatever its vowels, and comes back in the page\'s own words', () => {
  const p = page('قال: يَنْبَغِي لِلْإِنْسَانِ أَنْ يَعْرِفَ شَرَفَ زَمَانِهِ (١)، وَقَدْرَ وَقْتِهِ.');
  const hit = locate(p, 'ينبغي للانسان ان يعرف شرف زمانه وقدر وقته');
  assert.match(hit.text, /^يَنْبَغِي/); assert.equal(hit.exact, true);
});
test('one slipped word is mended from the page, a changed saying is refused', () => {
  const p = page('إضاعة الوقت أشد من الموت لأن إضاعة الوقت تقطعك عن الله والدار الآخرة والموت يقطعك عن الدنيا وأهلها');
  assert.match(locate(p, 'إضاعة الوقت أشد من الموت لأن ضياعة الوقت تقطعك عن الله والدار الآخرة').text, /لأن إضاعة الوقت/);
  assert.equal(locate(p, 'إضاعة الوقت أهون من الموت لأن الموت يقطعك عن الله والدار الآخرة كلها'), null);
  assert.equal(locate(p, 'حفظ الوقت واجب على كل مسلم عاقل'), null);
});
test('a saying cut a few words short is allowed to finish, a long one is left alone', () => {
  const p = page('صيام ست من شوال بعد فريضة رمضان سنة مستحبة وليست بواجبة. ويجوز تفريقها في الشهر كله على الصحيح من أقوال أهل العلم في ذلك عند الجمهور.');
  assert.match(locate(p, 'صيام ست من شوال بعد فريضة رمضان سنة مستحبة وليست').text, /بواجبة\.$/);
  assert.match(locate(p, 'ويجوز تفريقها في الشهر كله').text, /كله$/);
});
test('the model reads without vowels, the reader sees the page with them', async () => {
  const keep = globalThis.fetch, { env, sheets } = pretend('# حث على حفظ الزمان.\n> 1 | ينبغي للإنسان أن يعرف شرف زمانه\n= حث عليه.'), lib = globalThis.fetch;
  globalThis.fetch = async (u, o) => { const r = await lib(u, o); if (/pageContent/.test(u)) return r; const d = await r.json(); d.result.structuredContent.evidence.sources[0].text = 'يَنْبَغِي لِلْإِنْسَانِ أَنْ يَعْرِفَ شَرَفَ زَمَانِهِ وَقَدْرَ وَقْتِهِ، وَلَا يُضَيِّعَ مِنْهُ لَحْظَةً.'; return Response.json(d); };
  const a = (await post(env, { q: 'ما قدر الزمان؟' })).events.at(-1); globalThis.fetch = keep;
  assert.match(a.points[0].cites[0].quote, /^يَنْبَغِي لِلْإِنْسَانِ/); assert.ok(sheets.some(s => s.includes('ينبغي للإنسان أن يعرف')) && !sheets.some(s => s.includes('يَنْبَغِي')));
});
test('every school that was searched gets a seat', () => {
  const src = (b, aisle, n) => ({ b, p: 1, aisle, main: true, title: 'ك' + b, text: ('حكم صيام ستة أيام من شوال عند أهل المذهب رقم ' + b + ' مستحب بعد رمضان. ').repeat(n) });
  const out = passages([src(1, 14, 3), src(2, 14, 3), src(3, 14, 3), src(4, 15, 1), src(5, 16, 1), src(6, 17, 1)], 'صيام ستة أيام من شوال', ['صيام ستة أيام'], { max: 4 });
  assert.ok([14, 15, 16, 17].every(a => out.some(w => w.src.aisle === a)));
});
test('the same words from two books become one point with two witnesses, two schools stay two', () => {
  const p = (text, b, quote) => ({ text, cites: [{ b, quote }] });
  const one = merge([p('يذكر الخطيب أن معناه رائحة التفاح.', 1, 'وتفسير سيبويه بالفارسية: رائحة التفاح.'), p('يذكر القفطي أن تفسيره رائحة التفاح.', 2, 'وتفسير سيبويه بالفارسية رائحة التفاح')]);
  assert.equal(one.length, 1); assert.deepEqual(one[0].cites.map(c => c.b), [1, 2]);
  assert.equal(merge([p('يستحب صيام ست من شوال عند الشافعية.', 1, 'ويسن صوم ست من شوال بعد رمضان'), p('يكره صيام ست من شوال عند مالك.', 2, 'وكره مالك صيام ست من شوال مخافة أن يلحق برمضان')]).length, 2);
});
test('a jurist is named with his school, as the library shelves his book', () => {
  assert.equal(school('يرى المجلسي عدم لزوم القراءة.', [{ cat: 15, author: 'محمد بن سالم المجلسي' }]), 'يرى المجلسي (من المالكية) عدم لزوم القراءة.');
  assert.equal(school('يرى الشافعي وجوبها.', [{ cat: 16, author: 'الريمي' }]), 'يرى الشافعي وجوبها.'); assert.equal(school('يرى الطبري ذلك.', [{ cat: 3, author: 'ابن جرير الطبري' }]), 'يرى الطبري ذلك.');
});
test('an empty opening is cut from a sentence, a real speaker is kept', () => {
  assert.equal(tidy('يرى النصوص أن شرف الزمان في اغتنامه.'), 'شرف الزمان في اغتنامه.'); assert.equal(tidy('وتشير النصوص إلى أن الوقت ثمين.'), 'الوقت ثمين.');
  assert.equal(tidy('يرى ابن القيم أن الوقت ثمين.'), 'يرى ابن القيم أن الوقت ثمين.'); assert.equal(tidy('يرى ابن الجوزي أن ينبغي للإنسان ذلك.'), 'يرى ابن الجوزي أنه ينبغي للإنسان ذلك.');
});
test('little words do not make a new question, order does', () => {
  assert.equal(gist('ما حكم صيام الست من شوال؟'), gist('هل يجوز صيام الست من شوال'));
  assert.notEqual(gist('حكم صلاة المرأة خلف الرجل'), gist('حكم صلاة الرجل خلف المرأة'));
  assert.notEqual(gist('متى صلاة الضحى'), gist('كيف صلاة الضحى'));
  assert.equal(core('ما حكم صيام الست من شوال؟'), 'صيام الست شوال');
});
test('the lines of a plan and of an answer are read, even when a mark is forgotten', () => {
  const p = readPlan('نوع: بحث\nباب: فقه\nموضوع: صيام ستة أيام من شوال\nعبارة: من صام رمضان ثم أتبعه ستا\nعبارة: كره مالك صيامها');
  assert.deepEqual([p.field, p.topics.length, p.phrases.length, p.outside], ['فقه', 1, 2, false]);
  const a = readAnswer('يرى الجمهور استحبابها.\n> 3 | يستحب صيام ست من شوال\n# وكرهها مالك.\n> [5] | فكره مالك ذلك\n= مستحبة عند الجمهور.\n? هل تصام متفرقة؟');
  assert.deepEqual([a.points.length, a.points[1].cites[0].n, a.lead, a.follow.length], [2, 5, 'مستحبة عند الجمهور.', 1]);
  assert.equal(readAnswer('لا جواب').none, true);
  assert.deepEqual(readCite('> 12 | «نص الاقتباس»'), { n: 12, quote: 'نص الاقتباس' }); assert.equal(readCite('# نقطة'), null);
  const w = readWeights('١ يوافق\n2) يزيد\n= تتفق الكتب.'); assert.deepEqual([w.tag.get(1), w.tag.get(2), w.lead], ['يوافق', 'يزيد', 'تتفق الكتب.']);
  assert.deepEqual([...readVerdicts('١ نعم\n2) لا\n٣: نعم')], [[1, true], [2, false], [3, true]]);
});

// the whole road with a pretend library, model and database
const TEXT = 'ينبغي للإنسان أن يعرف شرف زمانه وقدر وقته فلا يضيع منه لحظة في غير قربة. وقد كان جماعة من السلف يبادرون اللحظات ويحفظون الأوقات كلها.';
const pretend = (written, verdict = '١ نعم\n٢ نعم\n٣ نعم', title = 'فصل: قيمة الزمن') => {
  const asked = [], sheets = [], db = new Map(), uses = new Map();
  globalThis.fetch = async (u, o) => { if (/pageContent/.test(u)) return Response.json({ title }); const b = JSON.parse(o.body); return Response.json({ result: { structuredContent: { evidence: { sources: [{ book_id: 12028, page_id: 43, citation: { markdown: '[صيد الخاطر (ص ٣٣)](https://shamela.ws/book/12028/43)' }, navigation: {}, text: TEXT }] }, layers: [{ key: 'main', results: [{ book_id: 12028, author: 'ابن الجوزي', title: 'صيد الخاطر', page_id: 43 }] }] }, seen: b } }); };
  const AI = { run: async (m, i) => { const s = i.messages[0].content; asked.push(s.slice(0, 40)); sheets.push(i.messages[1].content); if (i.stream) return new Response(written.match(/[\s\S]{1,9}/g).map(x => 'data: ' + JSON.stringify({ choices: [{ delta: { content: x } }] }) + '\n\n').join('') + 'data: [DONE]\n\n').body; return { choices: [{ message: { content: s.includes('قارن كل نقطة') ? '١ يوافق\n= تتفق الكتب.' : s.includes('مسألتها الكبرى') ? 'مسألة: ما قيمة الوقت عند العلماء؟\nباب: آداب\nموضوع: حفظ الوقت\nعبارة: شرف زمانه وقدر وقته' : s.includes('أمين مكتبة') ? 'نوع: بحث\nباب: آداب\nموضوع: حفظ الوقت\nعبارة: شرف زمانه وقدر وقته' : s.includes('مدقّق') ? (s.includes('معلّم يشرح') ? '١ نعم\n٢ نعم' : s.includes('الجواب القصير') ? 'نعم' : verdict) : s.includes('جملة خبرية واحدة') ? '1 | لا صلة' : s.includes('نقاط ثابتة') ? 'خلاصة من النقاط.' : written } }], usage: { total_tokens: 10 } }; } };
  const run = (sql, v) => { if (/INSERT INTO uses/.test(sql)) { const k = v.join(); uses.set(k, (uses.get(k) || 0) + 1); return { results: [{ n: uses.get(k) }] }; } if (/^UPDATE answers SET hits/.test(sql)) return { results: db.has(v[0]) ? [{ body: db.get(v[0]) }] : [] }; if (/INSERT INTO answers/.test(sql)) db.set(v[0], v[2]); return { results: [] }; };
  const prepare = sql => ({ bind: (...v) => ({ first: async () => run(sql, v).results[0] || null, run: async () => run(sql, v), all: async () => run(sql, v), now: () => run(sql, v) }) });
  return { asked, sheets, db, env: { AI, DB: { prepare, batch: async l => l.map(x => x.now()) }, PER_DEVICE: '2' } };
};
const post = (env, body, headers = {}) => { const jobs = []; return handle(new Request('https://x/v1/ask', { method: 'POST', headers: { 'x-device': 'a'.repeat(20), ...headers }, body: JSON.stringify(body) }), env, { waitUntil: j => jobs.push(j) }).then(async r => { const t = await r.text(); await Promise.all(jobs); return { status: r.status, events: t.split('\n\n').filter(Boolean).map(l => JSON.parse(l.replace(/^data: /, ''))) }; }); };

test('an invented quotation never reaches the reader', async () => {
  const { env } = pretend('# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n# وقال إن النوم عبادة.\n> 1 | إن النوم كله عبادة عند أهل العلم\n= حث على حفظ الوقت.');
  const a = (await post(env, { q: 'كيف أحفظ وقتي؟' })).events.at(-1);
  assert.equal(a.t, 'answer'); assert.equal(a.points.length, 1);
  assert.equal(a.points[0].cites[0].quote, 'فلا يضيع منه لحظة في غير قربة.'); assert.equal(a.points[0].cites[0].author, 'ابن الجوزي');
});
test('true quotations are shown while the answer is still being written, false ones never', async () => {
  const { env } = pretend('# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n# وقال إن النوم عبادة.\n> 1 | إن النوم كله عبادة عند أهل العلم\n= حث على حفظ الوقت.');
  const quotes = (await post(env, { q: 'كيف أصون وقتي؟' })).events.filter(e => e.t === 'quote');
  assert.equal(quotes.length, 1); assert.equal(quotes[0].quote, 'فلا يضيع منه لحظة في غير قربة.');
});
test('a comparison is weighed against the open page, and an explanation never leaves it', async () => {
  const own = 'الوقت رأس مال الإنسان، ومن ضيعه فقد ضيع عمره كله بلا فائدة ترجى منه.';
  const said = '# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حث عليه.', base = { q: '', pick: '', before: '', own, page: null, title: 'ك', author: 'م', scope: { books: [], cats: [] } };
  const a = await answer(pretend(said).env, { ...base, mode: 'compare' }, () => {});
  assert.match(a.points[0].text, /^يوافق: /); assert.equal(a.lead, 'تتفق الكتب.'); assert.equal(a.points[0].cites[0].title, 'صيد الخاطر');
  const b = await answer(pretend('# رأس مال المرء وقته.\n> 1 | الوقت رأس مال الإنسان\n# كلام من خارج الصفحة.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= الوقت عمر.').env, { ...base, mode: 'explain' }, () => {});
  assert.equal(b.points.length, 1); assert.equal(b.points[0].cites[0].here, true);
});
test('the words of an editor are never given to the author', async () => {
  for (const h of ['مقدمة التحقيق', '[مقدمة التحقيق]', 'الفصل الثاني ترجمة المؤلف', 'الفصل الأول عن الناظم رحمه الله', 'وصف النسخ الخطية المعتمدة في التحقيق', 'المبحث الأول: التعريف بالمؤلف', 'الفصل الثاني: دراسة الكتاب']) assert.equal(kindOf(h), 'editor', h);
  for (const h of ['علل أخبار رويت في النكاح', 'مقدمة المؤلف', 'كتاب الصيام', 'باب في التعريف بالبيع', 'تحقيق القول في الروح', '']) assert.equal(kindOf(h), '', h);
  assert.equal(kindOf('٥- فهرس الموضوعات'), 'index');
  assert.equal(kindOf('', 'اتسم العصر العباسي بثروة فكرية عارمة تمثلت بالدراسات والعلوم', 255), 'editor'); assert.equal(kindOf('', 'اتسم العصر العباسي بثروة فكرية عارمة تمثلت بالدراسات والعلوم', 1426), ''); assert.equal(kindOf('مقدمة المؤلف', 'الحمد لله الذي جعل العلم حضارة', 600), '');
  const { env, sheets } = pretend('# جاء في مقدمة التحقيق أن حفظ الوقت مطلوب.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حث عليه.', undefined, 'مقدمة التحقيق');
  const a = (await post(env, { q: 'كيف أغتنم وقتي؟' })).events.at(-1);
  assert.equal(a.points[0].cites[0].author, 'من مقدمة التحقيق'); assert.ok(sheets.some(s => /\[1\] صيد الخاطر — من مقدمة المحقق/.test(s)) && !sheets.some(s => /\[1\] صيد الخاطر — ابن الجوزي/.test(s)));
});
test('a careless sentence over a true quotation is written again and judged again', async () => {
  const { env } = pretend('# أوجب ذلك على كل مسلم.\n> 1 | ينبغي للإنسان أن يعرف شرف زمانه\n= واجب.'), run = env.AI.run; let judged = 0;
  env.AI.run = async (m, i) => { const s = i.messages[0].content, say = t => ({ choices: [{ message: { content: t } }] }); return s.includes('الجواب القصير') ? say('نعم') : s.includes('مدقّق') ? say(judged++ ? '١ نعم' : '١ لا\n٢ لا') : s.includes('جملة خبرية واحدة') ? say('١ | يرى ابن الجوزي أن على الإنسان أن يعرف شرف زمانه.') : run(m, i); };
  const a = (await post(env, { q: 'ما منزلة الزمان؟' })).events.at(-1);
  assert.equal(a.points.length, 1); assert.match(a.points[0].text, /^يرى ابن الجوزي/); assert.equal(judged, 2); assert.equal(readMended('1 | لا صلة\n2 | قول').size, 1);
});
test('a slow plan is never billed twice', async () => {
  const { env } = pretend('# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حث عليه.'), run = env.AI.run, used = []; let plans = 0;
  env.AI.run = async (m, i) => { used.push(m.split('/').pop()); if (!i.stream && i.messages[0].content.includes('أمين مكتبة') && !plans++) await new Promise(r => setTimeout(r, 4200)); return run(m, i); };
  const a = (await post(env, { q: 'كيف تُعمر الأوقات؟' })).events.at(-1);
  assert.equal(a.points.length, 1); assert.equal(plans, 1); assert.ok(used.every(m => m.includes('gemma')));
});
test('a point about another matter is not a comparison', async () => {
  const said = '# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حث.', { env } = pretend(said), run = env.AI.run;
  env.AI.run = async (m, i) => i.messages[0].content.includes('قارن كل نقطة') ? { choices: [{ message: { content: '١ أجنبي\n= لا صلة.' } }] } : run(m, i);
  const a = await answer(env, { q: '', pick: '', before: '', own: 'الوقت رأس مال الإنسان، ومن ضيعه فقد ضيع عمره كله.', page: null, title: 'ك', author: 'م', scope: { books: [], cats: [] }, mode: 'compare' }, () => {});
  assert.equal(a.none, true);
});
test('a slow first token does not start a duplicate generation', async () => {
  const { env } = pretend('# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حث عليه.'), run = env.AI.run; let streams = 0;
  env.AI.run = async (m, i) => { if (i.stream && !streams++) await new Promise(r => setTimeout(r, 4700)); return run(m, i); };
  const t = Date.now(), a = (await post(env, { q: 'كيف أعمر زماني؟' })).events.at(-1);
  assert.equal(a.points.length, 1); assert.equal(streams, 1); assert.ok(Date.now() - t < 7000);
});
test('a stray quotation leaves the point, and the point stays', async () => {
  const { env } = pretend('# كان السلف يحفظون أوقاتهم.\n> 1 | جماعة من السلف يبادرون اللحظات ويحفظون الأوقات\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حفظوا الأوقات.', '١ نعم\n٢ لا');
  const a = (await post(env, { q: 'كيف كان السلف في أوقاتهم؟' })).events.at(-1);
  assert.equal(a.points.length, 1); assert.equal(a.points[0].cites.length, 1); assert.match(a.points[0].cites[0].quote, /السلف/);
});
test('a short answer that says more than its points is written again or left out', async () => {
  const { env } = pretend('# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n# عرف شرف الزمان.\n> 1 | يعرف شرف زمانه وقدر وقته\n= أوجب النوم.'), run = env.AI.run;
  env.AI.run = async (m, i) => i.messages[1].content.includes('الخلاصة:') ? { choices: [{ message: { content: '١ نعم\n٢ نعم\n٣ لا' } }] } : run(m, i);
  assert.equal((await post(env, { q: 'ما وصيته في الوقت؟' })).events.at(-1).lead, '');
});
test('an answer cut off in the middle keeps the lines it had proven', { timeout: 30000 }, async () => {
  const { env } = pretend(''), run = env.AI.run, text = '# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n# عرف شرف الزمان.\n> 1 | يعرف شرف زمانه وقدر وقته\n# وقال إن';
  env.AI.run = async (m, i) => i.stream ? new ReadableStream({ start(c) { c.enqueue(new TextEncoder().encode('data: ' + JSON.stringify({ choices: [{ delta: { content: text } }] }) + '\n\n')); } }) : run(m, i);
  const a = (await post(env, { q: 'بم أوصى في الوقت؟' })).events.at(-1);
  assert.equal(a.points.length, 2);
});
test('a claim its quotation does not carry is dropped, and the short answer is rewritten', async () => {
  const { env } = pretend('# كان السلف يبادرون اللحظات.\n> 1 | وقد كان جماعة من السلف يبادرون اللحظات\n# وأوجب ذلك على كل مسلم.\n> 1 | ينبغي للإنسان أن يعرف شرف زمانه\n# عرف شرف الزمان.\n> 1 | يعرف شرف زمانه وقدر وقته\n= أوجبه على كل مسلم.', '١ نعم\n٢ لا\n٣ نعم');
  const a = (await post(env, { q: 'ما قيمة الوقت؟' })).events.at(-1);
  assert.equal(a.points.length, 2); assert.equal(a.lead, 'خلاصة من النقاط.');
});
test('the same question is answered from memory, and the daily share is kept', async () => {
  const { env, asked } = pretend('# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حث عليه.');
  await post(env, { q: 'ما حكم إضاعة الوقت؟' }); const before = asked.length;
  const again = (await post(env, { q: 'هل يجوز إضاعة الوقت' })).events.at(-1);
  assert.equal(again.cached, true); assert.equal(asked.length, before);
  await post(env, { q: 'سؤال آخر عن العلم' });
  assert.equal((await post(env, { q: 'سؤال ثالث عن الأدب' })).events.at(-1).code, 'yours');
});
test('a pasted key is tried at once, and a dead one is called dead', async () => {
  const { env } = pretend(''), ask = async () => { const r = await handle(new Request('https://x/v1/key', { method: 'POST', headers: { 'x-device': 'a'.repeat(20), 'x-key': 'A'.repeat(39) } }), env, { waitUntil() {} }); return [r.status, await r.json()]; };
  globalThis.fetch = async () => Response.json({ models: [{ name: 'models/gemma-4-31b-it' }, { name: 'models/gemini-4-hydrogen' }, { name: 'models/other' }] });
  assert.deepEqual(await ask(), [200, { ok: true, write: ['gemma-4-31b-it'], deep: ['gemini-4-hydrogen'] }]);
  globalThis.fetch = async () => Response.json({ error: { message: 'API key not valid. Please pass a valid API key.' } }, { status: 400 });
  assert.deepEqual(await ask(), [400, { error: 'key' }]);
});
test('when the shared share is spent the reader is told so, and a key of their own still works', async () => {
  const { env, asked } = pretend('# حث.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حث.'), prepare = env.DB.prepare;
  env.DB.prepare = sql => /who='house'/.test(sql) && /^SELECT/.test(sql) ? { bind: () => ({ first: async () => ({ n: 9e9 }) }) } : prepare(sql);
  assert.equal((await post(env, { q: 'ما فضل الوقت؟' })).events.at(-1).code, 'spent'); assert.equal(asked.length, 0);
});
test('bad requests are refused before anything is spent', async () => {
  const { env, asked } = pretend('');
  const status = async (b, h) => { const r = await handle(new Request('https://x/v1/ask', { method: 'POST', headers: h || { 'x-device': 'a'.repeat(20) }, body: typeof b === 'string' ? b : JSON.stringify(b) }), env, { waitUntil() {} }); return [r.status, (await r.json()).error]; };
  assert.deepEqual(await status({ q: '' }), [400, 'question']); assert.deepEqual(await status({ q: 'x', mode: 'explain' }), [400, 'page']);
  assert.deepEqual(await status('{'), [400, 'request']); assert.deepEqual(await status({ q: 'سؤال طويل' }, {}), [400, 'device']); assert.deepEqual(await status({ q: 'سؤال طويل' }, { 'x-device': 'a'.repeat(20), 'x-key': 'bad key!' }), [400, 'key']);
  assert.equal(asked.length, 0);
});
test('a quiz question with two right answers is thrown out', async () => {
  const { env } = pretend('# السؤال الأول\nماذا يعرف الإنسان؟\n+ شرف زمانه\n- قيمة ماله\n- نسب أهله\n> 1 | ينبغي للإنسان أن يعرف شرف زمانه\n# ماذا كان السلف يبادرون؟\n+ اللحظات\n- الأوقات\n- الأسواق\n> 1 | يبادرون اللحظات ويحفظون الأوقات كلها'), run = env.AI.run;
  env.AI.run = async (m, i) => i.messages[0].content.includes('مدقّق اختبارات') ? { choices: [{ message: { content: '١ نعم\n٢ لا' } }] } : run(m, i);
  const { cost, ...a } = await answer(env, { mode: 'quiz', q: '', pick: '', before: '', own: TEXT, page: null, title: 'ك', author: 'م', scope: { books: [], cats: [] } }, () => {});
  assert.equal(a.quiz.length, 1); assert.equal(a.quiz[0].q, 'ماذا يعرف الإنسان؟');
});
test('a quiz keeps only questions the page can prove', async () => {
  const { env } = pretend('# ماذا يعرف الإنسان؟\n+ شرف زمانه\n- قيمة ماله\n- نسب أهله\n- صنعة قومه\n> 1 | ينبغي للإنسان أن يعرف شرف زمانه\n# سؤال بلا دليل؟\n+ نعم\n- لا\n- ربما\n- أحيانا\n> 1 | كلام لا وجود له في الصفحة أصلا');
  const { cost, ...a } = await answer(env, { mode: 'quiz', q: '', pick: '', before: '', own: TEXT, page: null, title: 'ك', author: 'م', scope: { books: [], cats: [] } }, () => {});
  assert.equal(a.quiz.length, 1); assert.equal(a.quiz[0].right, 'شرف زمانه');
});
test('one writer and one checker cover a selected passage, with no shared copy of personal text', async () => {
  const { env, asked, sheets, db } = pretend('# حفظ وقته.\n> 1 | فلا يضيع منه لحظة في غير قربة');
  const a = (await post(env, { mode: 'explain', text: 'كلمات '.repeat(1030) + TEXT, pick: 'فلا يضيع منه لحظة في غير قربة' })).events.at(-1);
  assert.equal(a.points.length, 1);
  assert.equal(asked.length, 2);
  assert.ok(sheets.every(x => x.includes('لحظة في غير قربة') && x.length < 2100));
  assert.equal(db.size, 0);
});
test('missing verdicts do not authorize claims, and no silent deep retry', async () => {
  const { env, asked } = pretend('# قول مرسل\n> 1 | فلا يضيع منه لحظة في غير قربة', 'غير معلوم');
  const a = (await post(env, { q: 'هل قال ذلك؟' })).events.at(-1);
  assert.equal(a.none, true);
  assert.equal(asked.filter(x => x.includes('أمين مكتبة')).length, 1);
});
test('a different number or negation is a different question', async () => {
  const { env } = pretend('# حفظ وقته.\n> 1 | فلا يضيع منه لحظة في غير قربة');
  env.PER_DEVICE = 5;
  for (const q of ['هل يجوز صيام 3 أيام', 'هل يجوز صيام 5 أيام', 'هل يجوز ألا أصوم 5 أيام']) {
    const a = (await post(env, { q })).events.at(-1);
    assert.ok(a.points && !a.cached);
  }
});
test('scheduled cleanup runs without invoking any model unless explicitly enabled', async () => {
  const statements = [];
  const env = {
    GEMINI_KEY: 'mock',
    DB: {
      prepare(sql) { statements.push(sql); return { bind: () => ({}) }; },
      batch: async requests => assert.equal(requests.length, 2),
    },
    AI: { run: () => assert.fail('unexpected scheduled generation') },
  };
  assert.equal(await polish(env), 0);
  assert.deepEqual(statements.map(s => s.split(' ')[2]), ['uses', 'answers']);
});
test('a normal question uses three calls including independent checking, an identical repeat uses none', async () => {
  const { env, asked } = pretend('# حفظ وقته.\n> 1 | فلا يضيع منه لحظة في غير قربة');
  const q = 'كيف تحفظ وقتك؟';
  await post(env, { q });
  assert.equal(asked.length, 3);
  assert.equal((await post(env, { q })).events.at(-1).cached, true);
  assert.equal(asked.length, 3);
});
test('a chosen dictionary word skips planning and an empty writer is still metered', async () => {
  const { env, asked } = pretend('# وقتِه: زمانه.\n> 1 | شرف زمانه وقدر وقته');
  const base = { q: '', pick: 'وقته', before: '', own: TEXT, page: null, title: 'كتاب', author: '', scope: { books: [], cats: [] } };
  const word = await answer(env, { ...base, mode: 'words' }, () => {});
  assert.equal(word.points.length, 1);
  assert.equal(asked.length, 2);
  const usage = { tokens: 0, models: [] };
  const broken = { ...env, naps:new Map(), AI:{ run:async () => ({response:' ',usage:{total_tokens:13}}) } };
  await assert.rejects(answer(broken, { ...base, mode: 'quiz' }, () => {}, usage), /think/);
  assert.equal(usage.house, 26);
  assert.equal(usage.models.length, 2);
});
test('a comparison drops the irrelevant point without comparing the same evidence again', async () => {
  const { env } = pretend('# حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n# مبادرة السلف.\n> 1 | جماعة من السلف يبادرون اللحظات');
  const run = env.AI.run;
  let checks = 0;
  env.AI.run = async (m,i) => {
    if(!i.messages[0].content.includes('قارن كل نقطة')) return run(m,i);
    checks++;
    return { response: '1 أجنبي\n2 يوافق\n= خلاصة تحتوي على شيء زائد' };
  };
  const a = await answer(env, { q: '', pick: '', before: '', own: TEXT, page: null, title: 'كتاب', author: '', scope: { books: [], cats: [] }, mode: 'compare' }, () => {});
  assert.equal(checks, 1);
  assert.equal(a.lead,'');
  assert.equal(a.points.length, 1);
  assert.match(a.points[0].text, /^يوافق:/);
});

test('preserve numbers, negation and exceptions when recovering a quotation', () => {
  const p = page('لا يجوز تبديل العدد المكتوب في هذه الصفحة، وقد حفظ الطالب ٢٧ بيتًا في ذلك اليوم قبل الغروب.');
  assert.equal(locate(p, 'يجوز تبديل العدد المكتوب في هذه الصفحة'), null);
  assert.equal(locate(p, 'وقد حفظ الطالب ٣٧ بيتا في ذلك اليوم قبل الغروب'), null);
  assert.equal(locate(p, 'وقد حفظ الطالب بيتا في ذلك اليوم قبل الغروب'), null);
  assert.match(locate(p, 'وقد حفظ الطالب 27 بيتا في ذلك اليوم').text, /٢٧/);
  assert.equal(locate(page('قرأ الطلاب إلا ثلاثة منهم أول الكتاب في الفجر'), 'قرأ الطلاب ثلاثة منهم أول الكتاب في الفجر'), null);
  assert.ok(locate(page('حفظ القارئ كلام المؤلف (١) ثم أعاده لأصحابه'), 'حفظ القارئ كلام المؤلف ثم أعاده لأصحابه'));
});

test('merge keeps opposite claims, different quantities and independent legal schools', () => {
  const point = (text, cat, quote = 'هذا القول يذكره أهل العلم في هذه المسألة بعينها.') => ({text, cites:[{b:cat,cat,quote}]});
  assert.equal(merge([point('يصح العمل بهذا القول عندهم',1),point('لا يصح العمل بهذا القول عندهم',2)]).length,2);
  assert.equal(merge([point('يستمر العمل مدة ٣ أيام.',1),point('يستمر العمل مدة ٤ أيام.',2)]).length,2);
  assert.equal(merge([point('رأي العلماء في المسألة معروف',14),point('رأي العلماء في المسألة معروف',16)]).length,2);
});

test('windows are contiguous original text, unique within a voice and retain each aisle', () => {
  const intro = 'قال أهل العلم إن أول ما ينبغي لطالب العلم أن يحفظ وقته من الضياع وأن يصون لسانه عن السوء. ';
  const text = intro + 'تعلّم الطالب القراءة في المدرسة وكتب ملاحظاته عن كل باب واستخرج من تلك الملاحظات الفوائد الكثيرة. '.repeat(7);
  const source = (b,aisle) => ({b,p:1,aisle,author:'الكاتب',text});
  const rows = passages([source(1,1),source(2,1),source(3,2)], 'حفظ الوقت', ['يحفظ وقته'], {size:190});
  assert.deepEqual(rows.map(x=>x.src.aisle), [1,2]);
  for (const w of rows) assert.equal(w.src.text.slice(w.at,w.at+w.text.length), w.text);
  assert.ok(rows.every(x=>x.text.includes('يحفظ وقته')));
});

test('repeat compression preserves nearby changed repetitions and final condition', () => {
  const a = 'طلب المعلم من كل طالب أن يقرأ خمس صفحات من الكتاب في الصباح ثم يلخص ما فهمه في ثلاث جمل يوميًا. ';
  const change = a.replace('خمس','ست');
  const end = 'إلا يوم الجمعة.';
  const text = compactSource(a.repeat(4) + change + end);
  assert.match(text,/تكرّر حرفيًا ×4/);
  assert.ok(text.includes(change.trim()) && text.endsWith(end));
  assert.equal(compactSource(a+change).includes('تكرّر'),false);
});

test('selected words stay in the focused window even at the end of a long page', () => {
  const before = 'بداية الجملة التي تسبق النص من الكتاب. '.repeat(150);
  const pick='ذهب القارئ بصحبة أخيه إلى المكتبة فاختار ثلاثة كتب';
  const full=before+pick+' ثم رجع.';
  const w=pageWindow(page(full),pick,false,true);
  assert.ok(w.includes(pick) && w.endsWith('ثم رجع.') && w.length <= 940);
  assert.equal(pageWindow(page(full),pick,true,true),full);
});

test('repeated claims are checked once, a wrong citation number is never reassigned', async () => {
  const claim = '# حفظ وقته.\n> 1 | فلا يضيع منه لحظة في غير قربة\n';
  const {env,asked,sheets}=pretend(claim + claim + '# بادر السلف بالأوقات.\n> 1 | جماعة من السلف يبادرون اللحظات ويحفظون الأوقات');
  const a=(await post(env,{q:'كيف يحفظ الإنسان وقته؟'})).events.at(-1);
  assert.equal(a.points.length,2);
  assert.equal(asked.length,3);
  assert.equal(sheets.at(-1).split('حفظ وقته.').length-1,1);
  const bad=pretend('# حفظ وقته.\n> 7 | فلا يضيع منه لحظة في غير قربة');
  const wrong=(await post(bad.env,{mode:'explain',text:TEXT})).events.at(-1);
  assert.ok(wrong.none);
  assert.equal(bad.asked.length,1);
});

test('a quote outside the text shown to the writer cannot be invented or streamed', async () => {
  const {env,asked}=pretend('# بادر السلف بالأوقات.\n> 1 | جماعة من السلف يبادرون اللحظات ويحفظون الأوقات\n');
  const pick='كلما أقبل على الكتاب وجد متعة جديدة في القراءة';
  const response=await post(env,{mode:'explain',text:pick+' ثم جلس يقرأ الكتاب من أوله إلى آخره.'.repeat(80)+TEXT,pick});
  assert.equal(response.events.some(e=>e.t==='quote'),false);
  assert.ok(response.events.at(-1).none);
  assert.equal(asked.length,1);
});

test('invalid and repeated quiz options are removed before spending a checking call',async()=>{
  const {env,asked}=pretend('# ماذا يعرف الإنسان؟\n+ شرف زمانه\n- شَرَفُ زَمَانِهِ!\n- نسب أهله\n- صنعة قومه\n> 1 | ينبغي للإنسان أن يعرف شرف زمانه');
  const a=(await post(env,{mode:'quiz',text:TEXT})).events.at(-1);
  assert.equal(asked.length,1);
  assert.ok(a.none);
});
