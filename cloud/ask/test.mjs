// node --test cloud/ask/test.mjs
import assert from 'node:assert/strict';
import test from 'node:test';
import { compactSource, core, fold, gist, locate, merge, passages, tidy } from './text.mjs';
import { readAnswer, readCite, readMended, readPlan, readVerdicts, readWeights } from './think.mjs';
import { answer, handle, pageWindow, polish, school } from './worker.mjs';
import { kindOf, lanes, soon } from './shamela.mjs';

test('release headers identify deployment without invalidating existing answers', async () => {
  const r = await handle(new Request('https://x/v1/ask'), {}, { waitUntil() {} });
  assert.equal(r.status, 200);
  assert.equal(r.headers.get('X-Waqti-Version'), '5.0.0');
  assert.equal((await r.json()).version, 14);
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
const post = (env, body, headers = {}) => { const jobs = []; return handle(new Request('https://x/v1/ask', { method: 'POST', headers: { 'x-device': 'a'.repeat(20), ...headers }, body: JSON.stringify(body) }), env, { waitUntil: j => jobs.push(j) }).then(async r => { const t = await r.text(); await Promise.all(jobs); return { status: r.status, events: t.split('\n\n').filter(l => l.startsWith('data:')).map(l => JSON.parse(l.replace(/^data: /, ''))) }; }); };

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
  assert.equal(a.points.length, 1); assert.equal(plans, 1); assert.equal(used.filter(m => m.includes('deepseek')).length, 1);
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
  assert.equal((await post(env, { q: 'ما وصيته في الوقت؟' })).events.at(-1).lead, 'خلاصة من النقاط.');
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
test('a pasted key is tried at once, and a dead one is called dead', async () => {
  const { env } = pretend(''), ask = async () => { const r = await handle(new Request('https://x/v1/key', { method: 'POST', headers: { 'x-device': 'a'.repeat(20), 'x-key': 'A'.repeat(39) } }), env, { waitUntil() {} }); return [r.status, await r.json()]; };
  globalThis.fetch = async () => Response.json({ models: [{ name: 'models/gemma-4-31b-it' }, { name: 'models/gemini-4-hydrogen' }, { name: 'models/other' }] });
  assert.deepEqual(await ask(), [200, { ok: true, write: ['gemma-4-31b-it'], deep: ['gemini-4-hydrogen'] }]);
  globalThis.fetch = async () => Response.json({ error: { message: 'API key not valid. Please pass a valid API key.' } }, { status: 400 });
  assert.deepEqual(await ask(), [400, { error: 'key' }]);
});
test('when the shared share is spent the reader is told so, and a key of their own still works', async () => {
  const { env, asked } = pretend('# حث.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حث.'), prepare = env.DB.prepare;
  env.DB.prepare = sql => /who='neurons'/.test(sql) && /^SELECT/.test(sql) ? { bind: () => ({ first: async () => ({ n: 9e9 }) }) } : prepare(sql);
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
      batch: async requests => assert.equal(requests.length, 3),
    },
    AI: { run: () => assert.fail('unexpected scheduled generation') },
  };
  assert.equal(await polish(env), 0);
  assert.deepEqual(statements.map(s => s.split(' ')[2]), ['uses', 'answers', 'flags']);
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
  assert.ok(usage.house > .5 && usage.house < 3); // neurons, of three empty answers
  assert.equal(usage.models.length, 3);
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

test('a late shelf is not waited for once enough has arrived, and only two searches run at a time', async () => {
  const t = Date.now(), wait = (ms, v) => new Promise(r => setTimeout(r, ms, v));
  assert.deepEqual(await soon([() => wait(20, 'أ'), () => wait(3000, 'ب')], got => got.length > 0, 60), ['أ']); assert.ok(Date.now() - t < 1000);
  await assert.rejects(soon([() => Promise.reject(new Error('shamela: busy'))], () => true), /busy/);
  let now = 0, most = 0; const lane = lanes(2);
  await Promise.all([1, 2, 3, 4, 5].map(() => lane(async () => { most = Math.max(most, ++now); await wait(10); now--; }))); assert.equal(most, 2);
});
test('when one model is down the next one answers', async () => {
  const { env } = pretend('# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حث عليه.'), run = env.AI.run; env.naps = new Map();
  env.AI.run = async (m, i) => { if (m.includes('deepseek')) throw new Error('5028: deprecated'); return run(m, i); };
  assert.equal((await post(env, { q: 'كيف تُحفظ ساعات العمر؟' })).events.at(-1).points.length, 1);
});

// the real tables, for what depends on counting
const { DatabaseSync } = await import('node:sqlite'), { readFileSync } = await import('node:fs');
const tables = env => {
  const db = new DatabaseSync(':memory:'); db.exec(readFileSync(new URL('./schema.sql', import.meta.url), 'utf8'));
  const go = (sql, v) => { const q = db.prepare(sql.replace(/\?(\d)/g, '@p$1')), named = Object.fromEntries(v.map((x, i) => ['p' + (i + 1), x]).filter(([k]) => sql.includes('?' + k[1]))); return { results: q.all(named) }; };
  env.DB = { prepare: sql => ({ bind: (...v) => ({ first: async () => go(sql, v).results[0] || null, run: async () => go(sql, v), all: async () => go(sql, v), now: () => go(sql, v) }) }), batch: async l => l.map(x => x.now()) };
  return who => db.prepare('SELECT n FROM uses WHERE who LIKE ?').get(who)?.n || 0;
};
const GOOD = '# حث على حفظ الوقت.\n> 1 | فلا يضيع منه لحظة في غير قربة\n= حث عليه.';
test('an answer lost on the way is opened again without paying twice', async () => {
  const { env, asked } = pretend(GOOD), used = tables(env);
  assert.equal((await post(env, { q: 'كيف أحفظ عمري؟' })).events.at(-1).left, 1); const calls = asked.length;
  const again = (await post(env, { q: 'كيف أحفظ عمري؟' })).events.at(-1);
  assert.equal(again.cached, true); assert.equal(again.points.length, 1); assert.equal(asked.length, calls);
  assert.equal(used('d:%'), 1); assert.equal(used('run:%'), 0); assert.equal(used('log:ok'), 1);
});
test('two phones asking the same thing together share one piece of work', async () => {
  const { env, asked } = pretend(GOOD), used = tables(env), run = env.AI.run;
  env.AI.run = async (m, i) => { await new Promise(r => setTimeout(r, 300)); return run(m, i); };
  const first = post(env, { q: 'بم تُعمر الساعات؟' }); await new Promise(r => setTimeout(r, 200));
  const [a, b] = await Promise.all([first, post(env, { q: 'بم تُعمر الساعات؟' }, { 'x-device': 'b'.repeat(20) })]);
  assert.equal(a.events.at(-1).points.length, 1); assert.equal(b.events.at(-1).cached, true); assert.equal(asked.length, 3);
});
test('when every writer is down the passages are shown and the question is given back', async () => {
  const { env } = pretend(GOOD), used = tables(env), run = env.AI.run; env.naps = new Map();
  env.AI.run = async (m, i) => { if (i.stream) throw new Error('capacity'); return run(m, i); };
  const a = (await post(env, { q: 'كيف أحفظ وقتي كله؟' })).events.at(-1);
  assert.equal(a.t, 'answer'); assert.equal(a.tired, true); assert.ok(a.seen.length > 0); assert.equal(a.left, 2); assert.equal(used('d:%'), 0); assert.equal(used('log:tired'), 1);
});
test('the same question is answered from memory, and the daily share is kept', async () => {
  const { env, asked } = pretend(GOOD), used = tables(env);
  assert.equal((await post(env, { q: 'ما حكم إضاعة الوقت؟' })).events.at(-1).left, 1); const before = asked.length;
  const again = (await post(env, { q: 'هل يجوز إضاعة الوقت' })).events.at(-1);
  assert.equal(again.cached, true); assert.equal(again.left, 1); assert.equal(asked.length, before);
  assert.equal((await post(env, { q: 'سؤال آخر عن العلم' })).events.at(-1).left, 0);
  assert.equal((await post(env, { q: 'سؤال ثالث عن الأدب' })).events.at(-1).code, 'yours');
  // what was paid for today still opens, and nothing more is taken
  assert.equal((await post(env, { q: 'ما حكم إضاعة الوقت؟' })).events.at(-1).left, 0); assert.equal(used('d:%'), 2);
});
test('nothing is taken before the answer is in hand, however the line breaks', async () => {
  const { env } = pretend(GOOD), used = tables(env), run = env.AI.run; let seen = null;
  env.AI.run = async (m, i) => { seen ??= used('d:%'); return run(m, i); };
  await post(env, { q: 'بم أعمر يومي؟' }); assert.equal(seen, 0); assert.equal(used('d:%'), 1);
  // the server is stopped half way: the reader still has his question
  const cut = pretend(GOOD), left = tables(cut.env), jobs = []; let stop, begun; const hung = new Promise((_, no) => { stop = no; }), at = new Promise(y => { begun = y; }); cut.env.naps = new Map(); cut.env.AI.run = () => { begun(); return hung; };
  const r = await handle(new Request('https://x/v1/ask', { method: 'POST', headers: { 'x-device': 'c'.repeat(20) }, body: JSON.stringify({ q: 'كيف أحفظ ليلتي؟' }) }), cut.env, { waitUntil: j => jobs.push(j) }); r.body.cancel().catch(() => {});
  await at; assert.equal(left('d:%'), 0); stop(new Error('stopped')); await Promise.all(jobs); assert.equal(left('d:%'), 0);
});
test('questions sent together do not slip past the four of the day, and a net that keeps changing its name is stopped', async () => {
  const { env } = pretend(GOOD), used = tables(env), run = env.AI.run; env.PER_DEVICE = '4'; env.AI.run = async (m, i) => { await new Promise(r => setTimeout(r, 30)); return run(m, i); };
  const all = (await Promise.all('أبجدهوزحطي'.split('').map(c => post(env, { q: 'كيف أحفظ وقتي في باب ' + c + ' من العلم؟' })))).map(x => x.events.at(-1)); assert.equal(all.filter(a => a.t === 'answer').length, 4); assert.equal(all.filter(a => a.code === 'yours').length, 6); assert.equal(used('d:%'), 4); assert.equal(used('w:%'), 0);
  assert.equal((await post(env, { q: 'سؤال بعد الأربعة عن الأدب' })).events.at(-1).code, 'yours');
  // a new name for every question, from one address
  env.PER_NET = '3'; const out = []; for (let k = 0; k < 5; k++) out.push((await post(env, { q: 'كيف أحفظ عمري في السنة ' + 'أبجده'[k] }, { 'x-device': 'new-name-of-phone-' + k, 'cf-connecting-ip': '10.0.0.7' })).events.at(-1)); assert.deepEqual(out.map(a => a.t === 'answer'), [true, true, true, false, false]); assert.equal(out[4].code, 'full'); assert.equal(used('w:%'), 0);
});
test('questions without an answer are never counted, but work cannot be asked for without end', async () => {
  const { env } = pretend('لا جواب'), used = tables(env); env.TRIES = '7';
  for (let k = 0; k < 7; k++) { const a = (await post(env, { q: 'سؤال لا جواب له رقم ' + 'أبجدهوز'[k] })).events.at(-1); assert.equal(a.none, true); assert.equal(a.left, 2); }
  assert.equal(used('d:%'), 0);
  assert.equal((await post(env, { q: 'سؤال آخر لا جواب له' })).events.at(-1).code, 'full');
});

// the library's own index, made here in small: three fatwas and a page from the books of two schools
const LETTERS = 'اللهمنيوبتعفرسقدكحجشطخصضذثزغظؤئءىةأإآ'.split('').filter((c, i, a) => a.indexOf(c) === i), oneByte = t => Buffer.concat([...t].map(c => c.codePointAt(0) < 128 ? Buffer.from(c) : LETTERS.includes(c) ? Buffer.from([128 + LETTERS.indexOf(c)]) : Buffer.concat([Buffer.from([255, Buffer.byteLength(c)]), Buffer.from(c)])));
const { gzipSync, deflateRawSync } = await import('node:zlib'), { key, words } = await import('./shelf.mjs'), { study, sentences, numbers } = await import('./study.mjs');
const shelfOf = (at, docs, terms, block, extra) => {
  const lists = new Map(), files = {}, u32 = a => new Uint8Array(Uint32Array.from(a).buffer), join = l => { const o = new Uint8Array(l.reduce((n, x) => n + x.length, 0)); let p = 0; for (const x of l) { o.set(x, p); p += x.length; } return o; };
  docs.forEach((d, i) => { const c = new Map(); for (const w of terms(d)) c.set(key(w), (c.get(key(w)) || 0) + 1); for (const [k, n] of c) { if (!lists.has(k)) lists.set(k, []); lists.get(k).push([i, n]); } });
  const keys = [...lists.keys()].sort((a, b) => a - b), posts = keys.map(k => { const o = []; let last = -1; for (const [d, n] of lists.get(k)) { let v = (d - last - 1) * 2 + (n > 1 ? 1 : 0); last = d; while (v > 127) { o.push(v & 127 | 128); v = Math.floor(v / 128); } o.push(v); if (n > 1) o.push(n); } return Uint8Array.from(o); });
  let from = 0; const off = posts.map(p => (from += p.length) - p.length), packs = []; for (let i = 0; i < docs.length; i += block) packs.push(new Uint8Array(gzipSync(docs.slice(i, i + block).map(d => d.join('\t')).join('\n'))));
  if (at === 'k/0/') { files[at + 'words.bin'] = u32([...keys, ...keys.map((k, i) => (Math.round(Math.log(lists.get(k).length) * 16) * 2 ** 24) + posts[i].length)]); files[at + 'post.bin.0'] = join(posts); const pack = new Uint8Array(deflateRawSync(oneByte(docs.map(d => d.join('\t')).join('\n')))); files[at + 'packs.bin'] = u32([pack.length]); files[at + 'pack.bin.0'] = pack; return files; }
  files[at + 'dict.bin'] = u32([...keys, ...off, ...posts.map(p => p.length), ...keys.map(k => lists.get(k).length)]); files[at + 'post.bin'] = join(posts); files[at + 'blocks.bin'] = u32(packs.map(p => p.length)); files[at + 'text.bin'] = join(packs);
  files[at + 'meta.json'] = new TextEncoder().encode(JSON.stringify({ n: docs.length, block, ...extra })); if (extra.lens) files[at + 'lens.bin'] = Uint8Array.from([...docs.map(d => words(d[4]).length), ...docs.map(d => words(d[5]).length)]); return files;
};
const FATWAS = [['w', 27107, 11, 501, 'حكم إفطار المرضع إذا خافت على ولدها', 'هل علي القضاء فقط إذا أفطرت خوفا على رضيعي؟', 'الحمد لله وحده.\u0001فالمرضع إذا خافت على ولدها فلها الفطر. فإن فعلت فعليها القضاء وإطعام مسكين عن كل يوم عند الجمهور. ودليله قوله تعالى: ﴿وعلى الذين يطيقونه فدية طعام مسكين﴾ (١) في سورة البقرة. وللاستزادة انظر الفتوى رقم: ٣٣.'],
  ['q', 26332, 12, 77, 'حكم صيام المسافر في رمضان', 'سافرت فهل أفطر؟', 'يجوز للمسافر الفطر في رمضان ويقضي مكانه يوما آخر بعد رجوعه.'], ['c', 21537, 13, 9, 'زكاة الحلي الملبوس', 'هل في حلي النساء زكاة؟', 'تجب الزكاة في الحلي إذا بلغ النصاب وحال عليه الحول عند جماعة من أهل العلم.']];
// a passage of a book: its page in the library, the printed volume and page, the chapter, the words
const PAGES = [[343, '2', '208', 'كتاب الصوم » [فصل في العوارض]', 'وحامل أو مرضع خاف على الولد أفطر وقضى بلا فدية عليه عندنا.'], [166, '', '91', 'باب الصيام', 'المرضع إن خافت على ولدها تفطر وتقضي وتطعم. وقال الشافعي في المرضع: عليها الفدية مع القضاء.']];
const SHELVES = (() => { const all = { ...shelfOf('f/', FATWAS, d => ['t', 'q', 'a'].flatMap((f, i) => words(d[4 + i]).map(w => f + ':' + w)), 6, { lens: true }), ...shelfOf('k/0/', PAGES, d => words(d[3] + ' ' + d[4]), 24, {}), 'k/head.json': new TextEncoder().encode(JSON.stringify({ parts: [{ n: 2, shelves: [[0, 0, 1], [1, 1, 2]], books: [[8183, 0, 0], [21597, 1, 1]] }, { n: 0, shelves: [], books: [] }], letters: LETTERS, names: { 8183: ['كتاب الحنفية - ت فلان', 'مؤلفه', 710], 21597: ['كتاب المالكية', 'مؤلفه', 0] }, pages: 900 })) };
  const cut = (n, a = 0, l) => { if (!all[n]) throw new Error('no ' + n); return all[n].slice(a, l === undefined ? undefined : a + l).buffer; }; return { get: async n => cut(n), range: async (n, a, l) => cut(n, a, l) }; })();
const SCRIPT = { 'أنت باحث في كتب': 'حكم إفطار المرضع إذا خافت على ولدها\nما يلزم المرضع إذا أفطرت\nالفطر لعذر\nمرضع/أرضع؛ أفطر/تفطر\nمرضع؛ ولد\nفقه', 'أمامك سؤال قارئ ومسألته، ثم فتاوى مرقمة': '1', 'أنت باحث دقيق في المكتبة الشاملة': 'الحكم: 0\nالفتوى: 5\nالدليل: 6\nالتفصيل:\nالحنفية: 1\nالمالكية: 2، 3', 'أنت مراجع شكاك لأجوبة الكتب': 'مسألته: ما يلزمها.\nيجيب: 1\nيكمل: 2، 3، 4\nغيرها: 0\nالخلاف: لا\nلم يجب: لا شيء\nالنتيجة: تام', 'أنت مراجع شكاك لأجوبة الفقه': 'مسألته: ما يلزمها.\nالنتيجة: تام.' };
const scripted = (over = {}) => { const { env, asked } = pretend('لا جواب'), old = env.AI.run; env.SHELVES = SHELVES; env.AI.run = async (m, i) => { const s = i.messages?.[0].content || '', k = Object.keys(SCRIPT).find(x => s.startsWith(x)); if (!i.messages) throw new Error('no meanings here'); return k ? (asked.push(k), { choices: [{ message: { content: over[k] ?? SCRIPT[k] } }], usage: { prompt_tokens: 1000, completion_tokens: 50 } }) : old(m, i); }; return { env, asked }; };
// the machinery of reading and judging is tried here on texts of which some are fatwas, by the rule that held until 2026-12-26 (READY = 1); the rule of today has its own tests below
const lenient = over => { const x = scripted(over); x.env.READY = '1'; return x; };
test('an answer from the library is the books\' own words, with its source, its proof and each school', async () => {
  const { env } = lenient(), used = tables(env), a = (await post(env, { q: 'أنا مرضع وخفت على ولدي فأفطرت، ماذا علي؟' })).events.at(-1);
  assert.equal(a.level, 'sure'); assert.equal(a.left, 1); assert.equal(used('d:%'), 1); assert.ok(used('neurons') > 30);
  // «فإن فعلت» leans on what is before it, so both are shown; the pointer to another fatwa and the footnote are not
  assert.equal(a.lead, 'فالمرضع إذا خافت على ولدها فلها الفطر. فإن فعلت فعليها القضاء وإطعام مسكين عن كل يوم عند الجمهور.');
  assert.deepEqual([a.from.title, a.from.author, a.from.at, a.from.b, a.from.n], [FATWAS[0][4], 'إسلام ويب', 'فتوى 501', 27107, 1]);
  const by = Object.fromEntries(a.points.map(p => [p.text, p.cites[0]])); assert.match(by['الدليل'].quote, /﴿وعلى الذين يطيقونه فدية طعام مسكين﴾ في سورة البقرة/);
  assert.deepEqual([by['عند الحنفية'].title, by['عند الحنفية'].at, by['عند الحنفية'].chapter, by['عند الحنفية'].p], ['كتاب الحنفية', 'ج ٢، ص ٢٠٨', 'فصل في العوارض', 343]); assert.equal(by['عند المالكية'].at, 'ص ٩١'); assert.deepEqual(a.stats.of, { books: 2, fatwas: 3 }); assert.equal(by['عند المالكية'].quote, 'المرضع إن خافت على ولدها تفطر وتقضي وتطعم.'); // what the book tells of another school is left out
  assert.equal(a.T, undefined); assert.equal(a.raw, undefined);
});
test('a doubtful answer is never called certain, and a question outside the books costs nothing', async () => {
  const near = lenient({ 'أنت مراجع شكاك لأجوبة الكتب': 'يجيب: 0\nيكمل: 1\nلم يجب: مقدار الإطعام في هذه الحال\nالنتيجة: ناقص.' }); tables(near.env); assert.equal((await post(near.env, { q: 'مرضع خافت على ولدها؟' })).events.at(-1).level, 'near');
  const out = lenient({ 'أنت باحث في كتب': 'سعر الهاتف\nخارج' }), used = tables(out.env), a = (await post(out.env, { q: 'كم سعر الهاتف الجديد؟' })).events.at(-1);
  assert.equal(a.outside, true); assert.equal(a.left, 2); assert.equal(used('d:%'), 0); assert.equal(out.asked.length, 1);
});
test('numbers are read in any hand, and long sentences part at their commas', () => {
  assert.deepEqual(numbers('٣، 5-7 و ٩'), [3, 5, 6, 7, 9]); assert.ok(sentences('كلمة طويلة هنا، '.repeat(60)).every(x => x.length <= 410));
});
test('a sentence that only sends the reader elsewhere is dropped, and it never cuts what follows it', () => {
  assert.deepEqual([...sentences('فقد بينا حكم قتل الحيوان المريض رحمة به وذلك في الفتوى رقم: ٢٢. ويحرم الوسم في الوجه.\nوقد سبق أن بينا أن الجمع جائز للمريض في الفتوى رقم: ٣.')], ['ويحرم الوسم في الوجه.', 'وقد سبق أن بينا أن الجمع جائز للمريض في الفتوى رقم: ٣.']);
});
test('a reader who copies the sentence instead of its number is understood, and one who writes the numbers under the name too', async () => {
  const read = 'أنت باحث دقيق في المكتبة الشاملة', copied = lenient({ [read]: 'الحكم: ٠\nالفتوى: فإن فعلت فعليها القضاء وإطعام مسكين عن كل يوم عند الجمهور.' }); tables(copied.env);
  const a = (await post(copied.env, { q: 'أنا مرضع وخفت على ولدي، ماذا علي؟' })).events.at(-1); assert.match(a.lead, /فعليها القضاء وإطعام مسكين/); assert.equal(a.level, 'sure');
  // the numbers may stand under the name, as the small model likes to write them
  const under = lenient({ [read]: '**الحكم**\n٠\n\nالفتوى\n5\n\nالحنفية\n1' }); tables(under.env); const b = (await post(under.env, { q: 'أنا مرضع مسافرة، ماذا علي؟' })).events.at(-1);
  assert.equal(b.level, 'sure'); assert.deepEqual(b.points.map(p => p.text), ['عند الحنفية']); assert.equal(under.asked.filter(k => k.startsWith('أنت مراجع شكاك')).length, 2);
});
test('a saying of a school that speaks of another matter is left out', async () => {
  const { env } = lenient({ 'أنت مراجع شكاك لأجوبة الكتب': 'يجيب: 1\nيكمل: 2\nغيرها: 3، 4\nالخلاف: لا\nالنتيجة: تام' }); tables(env); const a = (await post(env, { q: 'أنا مرضع وخفت على ولدي فأفطرت، ما الذي يلزمني؟' })).events.at(-1);
  assert.deepEqual(a.points.map(p => p.text), ['عند الحنفية']);
});
test('nothing is called certain on one opinion alone, or when something asked for was not answered', async () => {
  const level = async (first, second) => { const { env } = lenient({ 'أنت باحث دقيق في المكتبة الشاملة': 'الحكم: 0\nالفتوى: 5', 'أنت مراجع شكاك لأجوبة الكتب': first, 'أنت مراجع شكاك لأجوبة الفقه': second }); tables(env); return (await post(env, { q: 'أنا مرضع وخفت على ولدي، فما الذي علي؟' })).events.at(-1).level; };
  assert.equal(await level('يجيب: 1\nالنتيجة: تام', 'النتيجة: تام'), 'sure'); assert.equal(await level('يجيب: 1\nالنتيجة: تام', 'النتيجة: ناقص'), 'near');
  assert.equal(await level('يجيب: 1\nلم يجب: مقدار الإطعام عن كل يوم\nالنتيجة: تام', 'النتيجة: تام'), 'near'); assert.equal(await level('يجيب: 0\nيكمل: 0\nالنتيجة: تام', 'النتيجة: تام'), 'near');
  assert.equal(await level('يجيب: 0\nيكمل: 1\nالنتيجة: ناقص\nابحث: دعاء ختام المجلس؛ ما يقال في ختام المجلس', 'النتيجة: تام'), 'near'); // «ختام» is not «تام»
  assert.equal(await level('', 'النتيجة: تام'), 'near'); // a reviewer that does not answer proves nothing
});
test('what the reviewer read with a short ruling is shown with it', async () => {
  const read = 'أنت باحث دقيق في المكتبة الشاملة', { env } = lenient({ [read]: 'الفتوى: 4\nالتفصيل: 5' }); tables(env);
  const a = (await post(env, { q: 'أنا مرضع وخفت على ولدي، هل أفطر وماذا يلزمني بعد ذلك؟' })).events.at(-1);
  assert.equal(a.level, 'sure'); assert.match(a.lead, /فلها الفطر.*فعليها القضاء وإطعام مسكين/s); assert.ok(!a.points.some(p => p.kind === 'more' && /فعليها القضاء/.test(p.cites[0].quote)));
});
test('what is left of a reference is never shown as the ruling', async () => {
  const old = FATWAS[0][6], read = 'أنت باحث دقيق في المكتبة الشاملة';
  const { env } = lenient({ [read]: 'الفتوى: 4، 6' }); tables(env); const a = (await post(env, { q: 'أنا مرضع وخفت على ولدي، فما حكم فطري؟' })).events.at(-1);
  assert.ok(a.lead.length > 25 && !/^فقد تقدم$/.test(a.lead)); assert.equal(FATWAS[0][6], old);
});
test('what the reviewer calls the matter is looked for again, and an answer that stands alone takes the first place', async () => {
  const again = 'أنت باحث دقيق. أمامك سؤال قارئ ومسألته، وقد', { env } = lenient({ 'أنت باحث دقيق في المكتبة الشاملة': 'الحكم: 0\nالفتوى: 4' }); tables(env); let n = 0; const run = env.AI.run;
  env.AI.run = async (m, i) => { const s = i.messages?.[0].content || ''; if (s.startsWith('أنت مراجع شكاك لأجوبة الكتب')) return { choices: [{ message: { content: n++ ? 'يجيب: 2\nيكمل: 0\nغيرها: 1\nالخلاف: لا\nالنتيجة: تام' : 'يجيب: 0\nيكمل: 0\nغيرها: 0\nلم يجب: حكم زكاة الحلي الملبوس\nالنتيجة: ناقص\nابحث: زكاة الحلي الملبوس؛ هل في ذهب المرأة زكاة' } }], usage: {} }; if (s.startsWith(again)) return { choices: [{ message: { content: 'الحكم: ' + (/(\d+)\. تجب الزكاة في الحلي/.exec(i.messages[1].content) || [0, 0])[1] } }], usage: {} }; return run(m, i); };
  const a = (await post(env, { q: 'أنا مرضع وعندي ذهب ألبسه، ماذا علي فيه؟' })).events.at(-1); assert.equal(n, 2); assert.equal(a.level, 'sure'); assert.match(a.lead, /^تجب الزكاة في الحلي/); assert.equal(a.points.length, 0); // the first text was of another matter: it is not shown beside the answer
});
test('a book that speaks of the very case comes first, with its printed place, and the fatwa after it', async () => {
  const { env, asked } = scripted({ 'أنت باحث دقيق في المكتبة الشاملة': 'الحكم: 2\nالفتوى: 5\nالحنفية: 1' }); tables(env); const a = (await post(env, { q: 'أنا مرضع وخفت على ولدي فأفطرت، فما قول الكتب؟' })).events.at(-1);
  assert.equal(a.level, 'sure'); assert.match(a.lead, /^المرضع إن خافت على ولدها تفطر وتقضي وتطعم\./); assert.deepEqual([a.from.title, a.from.at, a.from.chapter, a.from.of], ['كتاب المالكية', 'ص ٩١', 'باب الصيام', 'book']); assert.equal(a.split, false);
  assert.deepEqual(a.points.map(p => p.kind), ['school', 'fatwa']); assert.equal(a.points[1].cites[0].of, 'fatwa'); assert.equal(asked.filter(k => k.startsWith('أنت مراجع شكاك')).length, 2);
});
test('where the books differ, no one saying is called the answer, and the reviewer is shown all of them', async () => {
  const { env } = scripted({ 'أنت باحث دقيق في المكتبة الشاملة': 'الحكم: 2\nالفتوى: 5\nالحنفية: 1' }); tables(env); const run = env.AI.run; let seen = '';
  env.AI.run = async (m, i) => (i.messages?.[0].content || '').startsWith('أنت مراجع شكاك لأجوبة الكتب') ? (seen = i.messages[1].content, { choices: [{ message: { content: 'يجيب: 1، 2\nيكمل: 3\nالخلاف: نعم، الحنفية لا يوجبون الفدية\nالنتيجة: تام' } }], usage: {} }) : run(m, i);
  const a = (await post(env, { q: 'أنا مرضع وأفطرت خوفا على ولدي، هل علي إطعام؟' })).events.at(-1); assert.equal(a.level, 'sure'); assert.equal(a.split, true); assert.match(seen, /3\) من كتاب «كتاب الحنفية» في فصل في العوارض:\nوحامل أو مرضع/);
});
test('a fatwa answers where no book speaks of the very case, and the books stay beside it', async () => {
  const { env } = lenient({ 'أنت باحث دقيق في المكتبة الشاملة': 'الحكم: 2\nالفتوى: 5', 'أنت مراجع شكاك لأجوبة الكتب': 'يجيب: 2\nيكمل: 1\nالخلاف: لا\nالنتيجة: تام' }); tables(env);
  const a = (await post(env, { q: 'أنا مرضع أفطرت لأجل ولدي في رمضان الماضي، ما الحكم؟' })).events.at(-1); assert.equal(a.level, 'sure'); assert.equal(a.from.of, 'fatwa'); assert.deepEqual(a.points.map(p => p.text), ['عند المالكية']);
});
test('legacy READY=1: two texts that answer only together are shown together', async () => {
  const { env } = lenient({ 'أنت باحث دقيق في المكتبة الشاملة': 'الحكم: 1\nالفتوى: 5', 'أنت مراجع شكاك لأجوبة الكتب': 'يجيب: 0\nيكمل: 1، 2\nالخلاف: لا\nالنتيجة: تام' }); tables(env);
  const a = (await post(env, { q: 'أنا مرضع أفطرت لولدي، ماذا علي وهل أطعم؟' })).events.at(-1); assert.equal(a.level, 'sure'); assert.equal(a.from.of, 'book'); assert.deepEqual(a.points.map(p => [p.text, p.kind]), [['تتمة الجواب', 'rest']]);
});
test('a quotation never begins in the middle of a sentence, where a lost «not» would turn it round', async () => {
  const { whole } = await import('./stacks.mjs'); assert.match(whole('غير السبيلين ينقض الوضوء، فلا ينتقض بالرعاف.', 'قال الشيخ كلاما. لم يثبت أن الخارج من').text, /^لم يثبت أن الخارج من غير السبيلين/);
  assert.equal(whole('نص تام.', 'انتهى ما قبله.').text, 'نص تام.'); assert.equal(whole('بقية جملة مبتورة. جملة تامة طويلة بعدها فيها الحكم كله.', null).text, 'جملة تامة طويلة بعدها فيها الحكم كله.'); assert.equal(whole('كلام بلا وقف أصلا', null).torn, true);
  const S = sentences('كلمة طويلة هنا، '.repeat(40) + 'انتهت. جملة ثانية تامة.'); assert.ok(S.cont.has(1) && !S.cont.has(0) && !S.cont.has(S.length - 1));
});

// the tools that need no model. Those that need the library itself run where a copy of it is at hand (WAQTI_LIB), and are passed over elsewhere
const { read: heirsOf, share } = await import('./heirs.mjs'), { matn } = await import('./page.mjs'), { asks } = await import('./quran.mjs');
test('a chain of narrators is cut from what is told, and nothing else is', () => {
  assert.equal(matn('حَدَّثَنَا عَبْدُ اللهِ بْنُ يُوسُفَ، أَخْبَرَنَا مَالِكٌ، عَنْ نَافِعٍ، عَنِ ابْنِ عُمَرَ أَنَّ رَسُولَ اللهِ ﷺ نَهَى عَنِ الْمُزَابَنَةِ'), '… ابْنِ عُمَرَ أَنَّ رَسُولَ اللهِ ﷺ نَهَى عَنِ الْمُزَابَنَةِ');
  assert.equal(matn('أنا عبد الله بن جعفر قال: ثنا أبو المليح، عن حبيب، عن عطاء قال: لا بأس أن يطوف الرجل بعد العصر'), '… لا بأس أن يطوف الرجل بعد العصر');
  for (const x of ['ومن أنشأ السفر في أثناء يوم من رمضان فله الفطر فيه', 'وسئل عن رجل طاف بالبيت فقال لا شيء عليه']) assert.equal(matn(x), x);
});
test('an estate is reckoned, never guessed', () => {
  const of = (text, sum = null) => share(heirsOf(text), sum), part = (a, who) => a.table.find(x => x.k.startsWith(who));
  const a = of('توفي رجل عن زوجة وأم وابنين وبنت'); assert.equal(a.total, 120); assert.deepEqual([part(a, 'wife').parts, part(a, 'mom').parts, part(a, 'son').parts, part(a, 'dau').parts], [15, 20, 68, 17]);
  const b = of('ماتت امرأة عن زوج وأختين شقيقتين وأم'); assert.equal(b.table.reduce((n, x) => n + x.parts, 0), b.total); // the shares are more than the estate: every one of them is lessened
  const c = of('توفي رجل عن زوجة وجد لأب وأخ شقيق وأخت شقيقة وابن عم وخال'); assert.equal(c.total, 20); assert.deepEqual(c.table.map(x => x.parts), [5, 6, 6, 3]); assert.match(JSON.stringify(c.barred), /ابن العم.*محجوب بالجد/); assert.deepEqual(c.womb, ['الخال']); assert.ok(c.other); // every one who was named is told his state
});
const { homedir } = await import('node:os'), fs = await import('node:fs'), LIB = (process.env.WAQTI_LIB || homedir() + '/.cache/waqti-lib') + '/', whole = { skip: fs.existsSync(LIB + 'k/head.json') && fs.existsSync(LIB + 'w/quran.bin') ? false : 'no copy of the library here' };
const cutOf = b => b.buffer.slice(b.byteOffset, b.byteOffset + b.length), DISK = { get: async n => cutOf(fs.readFileSync(LIB + n)), range: async (n, from, length) => { const h = fs.openSync(LIB + n, 'r'), b = Buffer.alloc(length); fs.readSync(h, b, 0, length, from); fs.closeSync(h); return cutOf(b); } };
const noModel = { run: async () => { throw new Error('a model was called'); } }, told = async (env, body, head) => (await post(env, body, head)).events.at(-1);
test('Quran, hadith, men, words and estates are answered by the books alone', whole, async () => {
  const { env } = pretend(GOOD), used = tables(env); Object.assign(env, { SHELVES: DISK, AI: noModel, naps: new Map() });
  for (const [q, kind, look] of [['كم عدد آيات سورة الملك؟', 'quran', /٣٠/], ['من هو سيبويه؟', 'people', /النحاة/], ['ما معنى المزابنة؟', 'words', /./], ['هل حديث «اطلبوا العلم ولو في الصين» صحيح؟', 'saying', /ضعيف/], ['توفي رجل عن زوجة وأم وابنين وبنت كيف تقسم التركة؟', 'heirs', /١٢٠/]]) {
    const a = await told(env, { q }); assert.equal(a.kind, kind, q); assert.match(a.lead, look, q); assert.equal(a.free, true, q); assert.equal(a.left, 2, q);
    for (const c of [...(a.from ? [a.from] : []), ...a.points.flatMap(p => p.cites)]) assert.ok(c.title && c.quote !== undefined, q + ': a source without a name'); }
  assert.equal(used('d:%'), 0); assert.equal(used('neurons'), 0);
});
test('what costs nothing stays open after the share of the day, and the rest does not', whole, async () => {
  const { env } = pretend(GOOD); tables(env); Object.assign(env, { SHELVES: DISK, AI: noModel, naps: new Map(), PER_DEVICE: '1' }); await env.DB.prepare('INSERT INTO uses(day,who,n) VALUES(?1,?2,1)').bind(new Date(Date.now() + 10800000).toISOString().slice(0, 10), 'd:' + 'a'.repeat(20)).run();
  const head = { 'x-device': 'a'.repeat(20) }; assert.equal((await told(env, { q: 'من هو سيبويه؟' }, head)).kind, 'people'); assert.equal((await told(env, { mode: 'heirs', heirs: { wife: 1, 'son:1': 2 }, sum: { n: 8000, unit: 'دينار' } }, head)).total, 16);
  assert.equal((await told(env, { q: 'ما حكم صيام يوم الجمعة منفردا؟' }, head)).code, 'yours');
});
test('a fatwa cut after its question is given its answer', async () => {
  const { answered } = await import('./study.mjs'), after = { text: 'الحمد لله، إذا وقع بالمرأة الطلاق الثلاث فإنها تحرم عليه.' };
  assert.match(answered({ text: 'وسئل عمن يقول إن المرأة تباح بدون نكاح ثان. أفتونا مأجورين. فأجاب رضي الله عنه:', after }).text, /فأجاب.*الحمد لله، إذا وقع/);
  const late = answered({ text: 'فهذا آخر الكلام على المسألة الأولى والله أعلم بالصواب وإليه المرجع والمآب. وسئل عن رجل طلق امرأته ثلاثا بكلمة واحدة هل تقع؟', after, torn: true }); assert.match(late.text, /^وسئل عن رجل/); assert.equal(late.torn, false);
  const whole_ = { text: 'سئل عن رجل طلق امرأته فأجاب: لا يقع إلا واحدة، لأن النبي ﷺ كان الطلاق على عهده كذلك، وهو قول طائفة من أهل العلم من السلف والخلف.', after }; assert.equal(answered(whole_), whole_);
});
test('what was only said, or objected, never passes for the ruling', async () => {
  const { whole } = await import('./stacks.mjs'), { sentences } = await import('./study.mjs');
  assert.equal(whole('تعاد خلف الفاسق، ومذهب الشافعي لا تعاد.', 'وليس لأحد أن يدع الجمعة. لكن تنازعوا هل تعاد؟ على قولين هما روايتان عن أحمد: قيل: ').text, 'على قولين هما روايتان عن أحمد: قيل: تعاد خلف الفاسق، ومذهب الشافعي لا تعاد.');
  assert.equal(whole('وهذا أول الباب.', 'تم الباب الأول.').text, 'وهذا أول الباب.');
  assert.match(sentences('فإن قيل:\nيجوز ذلك للحاجة عند كثير من الناس.')[0], /^فإن قيل: يجوز/);
  const S = sentences('فإن قيل إن ذلك جائز لأنه من العادات. والعادات أصلها الإباحة عند الجميع. قلنا هذا باطل لأن النص ورد بالمنع. والنص مقدم على العادة في كل حال.'); assert.deepEqual([...S.cont], [1]);
});
test('what the books ascribe to the Prophet is never told without what the men of hadith say of it', whole, async () => {
  const { facts } = await import('./facts.mjs'), env = { SHELVES: DISK }; for (const [q, never, must] of [['من قائل «النظافة من الإيمان»؟', /^هو للنبي/, /درجته/], ['من قائل «إنما الأعمال بالنيات»؟', /درجته/, /النبي ﷺ/]]) { const a = await facts(env, q); assert.doesNotMatch(a.lead, never, q); assert.match(a.lead, must, q); }
  const b = await facts(env, 'من قائل «حاسبوا أنفسكم قبل أن تحاسبوا»؟'); assert.match(b.lead, /عمر بن الخطاب/);
});
// the engine of three voices
const { DOUBT } = await import('./engine.mjs'), { lock } = await import('./lock.mjs');
test('degrees of kinship are never taken one for another', () => {
  const odd = lock('ما حكم الجمع في الزواج بين المرأة وبنت بنت خالتها؟', ['جمع/نكاح؛ امرأة/خالة']);
  assert.equal(odd('لا يجمع بين المرأة وبنت أختها في النكاح، ولا بنت بنت أختها'), 'kin'); assert.notEqual(odd('يجوز الجمع في النكاح بين المرأة وبنت بنت خالتها'), 'kin');
});
test('a grave matter is never called certain, and says where to turn', async () => {
  const { grave } = await import('./worker.mjs'); for (const q of ['ما حكم ختان الإناث؟', 'هل يجوز إجهاض الجنين المشوه؟', 'هل يجوز قتل المرتد؟', 'أفكر في الانتحار ما حكمه؟', 'هل يحق للزوج ضرب زوجته؟', 'طلقت زوجتي بسبب خلاف، ماذا أفعل؟', 'حلفت بالطلاق ألا أدخل بيته']) assert.ok(grave(q), q);
  for (const q of ['ما حكم صيام يوم الجمعة منفردا؟', 'ما نصاب زكاة الذهب؟', 'هل تصح الأضحية بشاة بلا قرن؟', 'ما حكم قتل الحشرات المؤذية؟', 'ما حكم ضرب الدف في العرس؟', 'هل يقع الطلاق في الحيض؟', 'ما عدة المطلقة الحامل؟']) assert.equal(grave(q), '', q);
});
test('what is not a verse never stands between the brackets of the Quran', whole, async () => {
  const { honest } = await import('./worker.mjs'), { env } = pretend(GOOD); tables(env); Object.assign(env, { SHELVES: DISK, AI: noModel, naps: new Map() }); await told(env, { q: 'كم عدد آيات سورة الملك؟' });
  const a = honest({ lead: '﴿إذا دفن الميت قبل الصلاة صلى علي القبر﴾ لأنه واجب', points: [{ cites: [{ quote: 'لقوله: ﴿ومن كان مريضا أو على سفر فعدة من أيام أخر﴾' }] }] });
  assert.equal(a.lead, '«إذا دفن الميت قبل الصلاة صلى علي القبر» لأنه واجب'); assert.match(a.points[0].cites[0].quote, /﴿ومن كان مريضا.*﴾/);
});

test('who may marry whom is reckoned: the degrees of kin, of marriage and of milk', async () => {
  const { plain, verdict, plantStory, reckon } = await import('./kin.mjs'), of = q => { const x = plain(q), v = x && verdict(x); return !v ? 'null' : v.ok ? 'yes' : v.forever ? 'no' : 'now'; };
  const CASES = {
    yes: ['هل يجوز أن أتزوج بنت خالي؟', 'هل يجوز أن أتزوج ابن عمتي؟', 'ما حكم الزواج من بنت بنت خالتي؟', 'هل يجوز أن أتزوج بنت عم أمي؟', 'هل يجوز أن أتزوج بنت خالة أبي؟', 'هل يجوز أن أتزوج أخت زوجتي بعد وفاتها؟', 'هل يجوز أن أتزوج أخت زوجتي بعد طلاقها؟', 'هل يجوز أن أتزوج أرملة أخي؟', 'هل يجوز أن أتزوج مطلقة خالي؟', 'هل يجوز للرجل أن يتزوج من أرملة ابن مطلقته؟', 'هل يجوز أن أتزوج بنت زوجة أبي؟', 'هل يجوز أن أتزوج أخت زوجة أبي؟', 'هل يجوز أن أتزوج أم زوجة أخي؟', 'هل يجوز أن أتزوج أم زوجة ابني؟', 'ما حكم الجمع في الزواج بين المرأة وبنت بنت خالتها؟', 'ما حكم الجمع بين المرأة وبنت عمها؟', 'هل يجوز الجمع بين المرأة وزوجة أبيها؟', 'هل زوج أختي محرم لي؟', 'هل أخو زوجي محرم لي؟', 'هل زوج خالتي محرم لي؟', 'هل ابن عمي محرم لي؟'],
    no: ['هل يجوز أن أتزوج بنت أخي؟', 'هل يجوز أن أتزوج بنت بنت أختي؟', 'هل يجوز أن أتزوج عمة أبي؟', 'هل يجوز أن أتزوج خالة أمي؟', 'هل يجوز أن أتزوج أم زوجتي؟', 'هل يجوز أن أتزوج جدة زوجتي؟', 'هل يجوز أن أتزوج مطلقة أبي؟', 'هل يجوز أن أتزوج أرملة ابني؟', 'هل يجوز أن أتزوج أرملة جدي؟', 'هل يجوز أن أتزوج بنت زوجتي؟', 'هل يجوز أن أتزوج حفيدة زوجتي؟', 'هل يجوز أن أتزوج أختي من الرضاع؟', 'هل يجوز أن أتزوج بنت أختي من الرضاعة؟', 'هل يجوز أن أتزوج عمي؟', 'هل زوج أمي محرم لي؟', 'هل عم أبي محرم لي؟', 'هل أبو زوجي محرم لي؟', 'هل زوج بنتي محرم لي؟', 'هل ابن زوجي محرم لي؟', 'هل خال أمي محرم لي؟'],
    now: ['هل يجوز أن أتزوج أخت زوجتي؟', 'هل يجوز أن أتزوج بنت أخت زوجتي؟', 'هل يجوز أن أتزوج خالة زوجتي؟', 'ما حكم زواج الرجل من حفيدة أخت زوجته؟', 'ما حكم الجمع بين المرأة وعمتها؟', 'ما حكم الجمع بين المرأة وبنت بنت أختها؟', 'ما حكم الجمع بين المرأة وخالة أمها؟', 'هل يجوز الجمع بين الأختين؟'],
    'null': ['هل يجوز أن أتزوج أخت أخي من الرضاع؟', 'ما حكم صيام يوم الجمعة منفردا؟', 'ما حكم زيارة قبر أمي؟', 'هل يجوز زواج المسلم من نصرانية؟', 'هل يجوز أن أدفع زكاتي لأختي؟', 'ما حكم سفر المرأة لمنحة علمية بدون محرم؟', 'ما حكم استعمال المحرم للشمسية؟']
  };
  for (const [want, L] of Object.entries(CASES)) for (const q of L) assert.equal(of(q), want, q);
  // four times of nursing: the schools part; a week of it: they do not
  const story = n => plantStory(`A = رجل\nB = زوجة A\nC = ابن أخت A\nD = بنت B\nرضاع: C < B ، عدد ${n}\nالسؤال: زواج C و D`); assert.equal(verdict(story(4)).split, true); assert.equal(verdict(story(99)).split, false); assert.equal(verdict(story(99)).forever, true);
  // the sister of the one who was nursed is not touched by it
  assert.equal(verdict(plantStory('A = رجل\nB = بنت عم A\nC = أخت B\nرضاع: C < أم A ، عدد ؟\nالسؤال: زواج A و B')).ok, true);
  // two readers who do not agree, or a story that leaves out who nursed: nothing is said
  const two = (a, b) => async () => [a, b], q = 'رضعت من خالتي وأريد الزواج من بنتها، هل يحل؟', y = 'A = رجل\nB = خالة A\nC = بنت B\nرضاع: A < B ، عدد ؟\nالسؤال: زواج A و C', n = 'A = رجل\nB = خالة A\nC = بنت B\nالسؤال: زواج A و C';
  assert.equal(await reckon(q, two(y, n)), null); assert.equal((await reckon(q, two(y, y))).forever, true); assert.equal(await reckon('ما حكم زواج رجل من بنت خالته التي رضعت مع أخته؟', two(y, y)), null);
});

test('an ordinary question with a colon is no saying', async () => {
  const { saying } = await import('./sayings.mjs'); for (const q of ['هل يجوز أن نقول: "العوض بوجه الكريم" عند الهم أو الخسارة؟', 'أيهما أفضل: حج التطوع، أم مساعدة الفقراء والمساكين؟', 'ما الأفضل: الصلاة في البيت أم المسجد؟', 'هل يصح أن يقول الإمام: استووا يرحمكم الله؟']) assert.equal(saying(q), null, q);
  for (const [q, who] of [['هل قال الشافعي: رأيي صواب يحتمل الخطأ؟', 'الشافعي'], ['هل ابن تيمية قال: ما يفعل أعدائي بي؟', 'ابن تيمية'], ['هل صح عن عمر: متى استعبدتم الناس؟', 'عمر'], ['هل كان عمر يقول: اللهم إني أعوذ بك من العجز؟', 'عمر']]) assert.equal(saying(q)?.who, who, q);
});

test('the memory opens the answer of the same question in other words, and of no other', async () => {
  const { Vault, recall, sign } = await import('./bank.mjs'), db = new DatabaseSync(':memory:'), sql = { exec: (t, ...v) => { const q = db.prepare(t); return /^SELECT/.test(t) ? q.all(...v.map(x => x instanceof ArrayBuffer ? new Uint8Array(x) : x)) : (q.run(...v.map(x => x instanceof ArrayBuffer ? new Uint8Array(x) : x)), []); } };
  const v = new Vault(sql), at = n => Array.from({ length: 1024 }, (_, i) => Math.sin(i * 7.3 + n)), bank = async (w, o = {}) => JSON.parse(JSON.stringify(v.serve(w, JSON.parse(JSON.stringify(o))))); assert.equal(sign(at(1)).length, 32);
  await bank('put', { id: 'a', q: 'حكم إبرة السكري للصائم', sig: sign(at(1)), ans: { lead: 'لا تفطر', level: 'sure' } }); await bank('put', { id: 'b', q: 'حكم بيع الذهب بالتقسيط', sig: sign(at(3)), ans: { lead: 'لا يجوز', level: 'sure' } });
  const say = (same, fits) => async (m, s, q) => Object.fromEntries(Object.keys(q).map(k => [k, { noul: k === 'same' ? same : fits }]));
  assert.deepEqual(await recall(bank, 'هل الأنسولين يفطر؟', sign(at(1.02)), say(.9, .9)), { lead: 'لا تفطر', level: 'sure', of: 'a' });
  assert.equal(await recall(bank, 'هل الأنسولين يفطر؟', sign(at(1.02)), say(.5, .9)), null); assert.equal(await recall(bank, 'هل الأنسولين يفطر؟', sign(at(1.02)), say(.9, .5)), null);
  let asked = 0; assert.equal(await recall(bank, 'سؤال بعيد', sign(at(5.1)), async () => { asked++; return { same: { noul: 1 }, full: { noul: 1 } }; }), null); assert.equal(asked, 0);
  // the memory survives a new start, and what readers complained of leaves it
  assert.equal(new Vault(sql).S.size, 2); await bank('drop', { id: 'a' }); assert.equal(await recall(bank, 'هل الأنسولين يفطر؟', sign(at(1.02)), say(.9, .9)), null);
});

test('another saying is shown only when two judges let it pass and it names what was asked about', async () => {
  const { mayStand } = await import('./other.mjs'), x = { q: 'ما حكم سنة الجمعة القبلية؟', lead: 'ليس للجمعة سنة قبلها', title: 'المجموع', quote: 'تسن قبل الجمعة ركعتان عند الشافعية', said: ['تسن سنة قبل الجمعة'] };
  const go = (mark, same, says) => mayStand(x, { ask: async () => String(mark), clef: async () => ({ same: { noul: same }, says: { noul: says } }) }); assert.equal((await go('١٠٠', .9, .8)).at(-1), true); assert.deepEqual(await go('0', .9, .8), [0]); assert.equal((await go(100, .9, .1)).at(-1), false); assert.equal((await go(100, .2, .9)).at(-1), false);
});

test('the night answers what is asked most, only from what is left of the free share', async () => {
  const { fill } = await import('./night.mjs'); let n = 0, spent = 0; const sent = [], env = left => (spent = left, { FILL: '1', FREE_NEURONS: '1000', DB: { prepare: () => ({ bind: () => ({ first: async () => ({ n: spent }) }) }) }, LIBRARY: { get: async () => ({ text: async () => ['س١', 'س٢', 'س٣', 'س٤', 'س٥', 'س٦'].join('\n') }) } }), bank = async () => ({ n: n++ }), send = async q => { sent.push(q); spent += 130; };
  assert.equal(await fill(env(700), send, { bank }), 0); assert.equal(sent.length, 0); assert.equal(await fill(env(0), send, { bank }), 4); assert.deepEqual(sent, ['س١', 'س٢', 'س٣', 'س٤']);
  assert.equal(await fill(env(0), send, { bank }), 2); assert.equal(await fill(env(0), send, { bank }), 0); assert.equal(await fill({ ...env(0), FILL: '0' }, send, { bank }), 0);
});

test('a ruling is told as the word of the house that gave it, without the torn ends of its page', async () => {
  const { voiceOf, whole_ } = await import('./worker.mjs'); assert.match(voiceOf({ from: { of: 'fatwa', author: 'إسلام ويب', title: 'حكم بيع سيارة', b: 27107 } }), /^هذه فتوى إسلام ويب،/); assert.match(voiceOf({ from: { of: 'web', author: 'الإسلام سؤال وجواب' } }), /الإسلام سؤال وجواب/); assert.match(voiceOf({ from: { of: 'book', b: 6910, title: 'المغني' } }), /^هذا من كتب الحنابلة/); assert.equal(voiceOf({ from: { of: 'book', b: 11430, title: 'الموسوعة الفقهية' } }), '');
  assert.equal(whole_('لا يبيح هذا العقد ما دام الشرط مذكورا فيه، وانظر تفصيل ذلك في الفتويين:'), 'لا يبيح هذا العقد ما دام الشرط مذكورا فيه.'); assert.match(whole_('القدر المستحب وهو الثلث) * (الشّرح) فيه مسائل (إحداها) يجب التسوية بين الأصناف كلها إذا وجدت، ولا يجوز تفضيل صنف على صنف'), /^يجب التسوية/);
});

test('the ruling comes from the books of the scholars; a ready fatwa only keeps them company', async () => {
  const read = 'أنت باحث دقيق في المكتبة الشاملة', both = 'الحكم: 2\nالفتوى: 5', first = 'أنت مراجع شكاك لأجوبة الكتب', second = 'أنت مراجع شكاك لأجوبة الفقه', go = async (over, q) => { const { env } = scripted(over); tables(env); return (await post(env, { q })).events.at(-1); };
  const a = await go({ [read]: both, [first]: 'يجيب: 1\nالخلاف: لا\nالنتيجة: تام' }, 'أنا مرضع أفطرت لأجل ولدي في رمضان الماضي، ما الحكم الآن؟'); assert.equal(a.level, 'sure'); assert.equal(a.from.of, 'book'); assert.match(a.lead, /المرضع إن خافت على ولدها/);
  // the fatwa may be shown, but last, and never as the ruling
  assert.ok(a.points.every((p, i) => p.kind !== 'fatwa' || i === a.points.length - 1)); assert.doesNotMatch(a.by || '', /فتوى/); assert.match(a.by, /^هذا من كتب المالكية/);
  // no book speaks of the matter: nothing is called a ruling, whatever a fatwa says
  const b = await go({ [read]: 'الحكم: 0\nالفتوى: 5', [first]: 'يجيب: 1\nالنتيجة: تام' }, 'أنا مرضع أفطرت لأجل ولدي في رمضان الأول، ما الحكم؟'); assert.notEqual(b.level, 'sure'); assert.ok(!b.from || b.from.of === 'book');
  // the two opinions are still asked for
  const level = async (x, y, q) => (await go({ [read]: both, [first]: x, [second]: y }, q)).level; assert.equal(await level('يجيب: 1\nالنتيجة: تام', 'النتيجة: ناقص', 'مرضع خافت على ولدها فأفطرت يوما واحدا، ماذا عليها؟'), 'near'); assert.equal(await level('', 'النتيجة: تام', 'مرضع خافت على ولدها فأفطرت يومين، ماذا عليها؟'), 'near');
});

test('what is a ready fatwa: the muftis of today and the sites, not the fatwas of the old', async () => {
  const { booksOnly, ready, readyBook } = await import('./ready.mjs'); for (const b of [107, 21537, 12293, 1708, 9087, 7686, 663]) assert.equal(readyBook(b), true, b); for (const b of [7289, 9690, 6137, 497, 11498, 21640, 6910, 11430, 384, 11210]) assert.equal(readyBook(b), false, b);
  assert.equal(ready({ kind: 'w', b: 0 }), true); assert.equal(ready({ kind: 'm', b: 11430 }), false); assert.equal(ready({ b: 8322, text: 'س: ما حكم كذا؟ ج: لا يجوز' }), true); assert.equal(ready({ b: 6910, text: 'مسألة: قال س: وهذا' }), false);
  const g = booksOnly({ lead: 'لا يجوز', level: 'sure', split: false, from: { of: 'web', author: 'إسلام ويب', quote: 'لا يجوز' }, points: [{ kind: 'book', cites: [] }] }); assert.deepEqual([g.lead, g.from, g.level, g.points.at(-1).kind], ['', null, 'books', 'fatwa']);
  const k = { lead: 'يجوز', level: 'sure', from: { of: 'book', b: 6910 }, points: [] }; assert.equal(booksOnly(k), k);
});

test('a fatwa only shows the way: what it quotes is found in the scholar\'s own book, word for word, or left', async () => {
  const { cited, quotes, stands } = await import('./cited.mjs'), a = 'فلا حرج في ذلك. قال ابن قدامة في المغني: وإن أخرجت الزوجة زكاة نفسها بإذن زوجها صح ذلك لأنه نائب عنها فيما يلزمه إخراجه من ماله. وقال رسول الله ﷺ: من صام رمضان إيمانا واحتسابا غفر له ما تقدم من ذنبه وما تأخر.';
  const Q = quotes(a); assert.equal(Q.length, 1); assert.match(Q[0].who, /ابن قدامة/); assert.equal(quotes(a).length, 1); // asked twice, the same
  const page = 'فصل في غيره. وإنْ أَخْرَجَتِ الزَّوْجَةُ زكاة نفسها بإذن زوجها صحّ ذلك؛ لأنه نائب عنها فيما يلزمه إخراجه من ماله، وإن كان بغير إذنه ففيه وجهان.'; assert.ok(stands(page, Q[0].w) > 0); assert.equal(stands('وإن أخرجت الزكاة إلى فقير واحد جاز ذلك عند أكثر أهل العلم ولم يلزمه غيره', Q[0].w), -1);
  const B = { names: { 6910: ['المغني لابن قدامة', 'ابن قدامة'], 107: ['فتاوى نور على الدرب', 'ابن باز'] }, look: async () => new Map([[3, [[1, 1], [2, 1]]]]), read: async () => [{ b: 107, p: 5, s: 5, text: page }, { b: 6910, p: 9, s: 3, text: page }] };
  const L = await cited(B, [{ a }]); assert.equal(L.length, 1); assert.equal(L[0].b, 6910); assert.match(L[0].text, /^وإنْ أَخْرَجَتِ/); assert.deepEqual(await cited(B, [{ a: 'لا يجوز ذلك.' }]), []);
});

test('a fatwa needed to complete a book cannot make it certain', async () => {
  const { env } = scripted({ 'أنت باحث دقيق في المكتبة الشاملة': 'الحكم: 1\nالفتوى: 5', 'أنت مراجع شكاك لأجوبة الكتب': 'يجيب: 0\nيكمل: 1، 2\nالخلاف: لا\nالنتيجة: تام' }); tables(env);
  const a = (await post(env, { q: 'أنا مرضع أفطرت لولدي، ماذا علي وهل أطعم؟' })).events.at(-1);
  assert.equal(a.level,'near');assert.equal(a.from.of,'book');
  assert.deepEqual(a.points.map(p=>p.kind),['fatwa']);
  const saved=(await post(env,{q:'أنا مرضع أفطرت لولدي، ماذا علي وهل أطعم؟'})).events.at(-1);
  assert.equal(saved.level,'near');assert.equal(saved.cached,true);
});
