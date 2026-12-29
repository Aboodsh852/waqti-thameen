// The public pages that the stores ask for: privacy, terms, support, and deleting an account without the app.
const DATE='٢٩ كانون الأول ٢٠٢٦', MAIL='alerteqaa.jo@gmail.com', CHANNEL='https://t.me/Waqti_th'
const STYLE=`:root{color-scheme:light dark;--ink:#092c34;--soft:#496970;--bg:#fff;--card:#f3f7f6;--teal:#05606a;--line:#e4eeee;--gold:#d9a747}
@media(prefers-color-scheme:dark){:root{--ink:#edf7f5;--soft:#aac3c5;--bg:#091e25;--card:#112f37;--teal:#91d8d8;--line:#23414a}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:17px/1.9 "IBM Plex Sans Arabic","Segoe UI",Tahoma,sans-serif}
header{background:linear-gradient(120deg,#061c2b,#06434a 60%,#0e6166);color:#fff;padding:44px 20px 60px}header p{margin:6px 0 0;opacity:.85}
.in{max-width:760px;margin:0 auto}main{background:var(--bg);border-radius:30px 30px 0 0;margin-top:-30px;padding:30px 20px 60px}
h1{font-size:30px;line-height:1.5;margin:0}h2{font-size:21px;margin:34px 0 6px}a{color:var(--teal)}ul{padding-inline-start:22px;margin:8px 0}li{margin:5px 0}
nav{display:flex;flex-wrap:wrap;gap:8px 18px;border-top:1px solid var(--line);margin-top:44px;padding-top:18px;font-size:15px}
form{background:var(--card);border-radius:22px;padding:20px;margin:18px 0;display:grid;gap:12px}label{font-weight:600;font-size:15px}
input{width:100%;font:inherit;padding:12px 14px;border-radius:14px;border:1px solid var(--line);background:var(--bg);color:var(--ink)}
button{font:inherit;font-weight:700;border:0;border-radius:99px;padding:13px;background:#05606a;color:#fff;cursor:pointer}button:disabled{opacity:.5}
.check{display:flex;gap:10px;align-items:start;font-weight:400}.check input{width:22px;height:22px;flex:none;margin-top:5px}#say{min-height:28px;font-weight:600}small{color:var(--soft)}`
const SCRIPT=`const f=document.forms[0],say=document.getElementById('say'),b=f.querySelector('button');
f.addEventListener('submit',async e=>{e.preventDefault();b.disabled=true;say.textContent='…';
const post=(p,d,t)=>fetch('/v1/'+p,{method:'POST',headers:{'content-type':'application/json',...(t&&{authorization:'Bearer '+t})},body:JSON.stringify(d)});
const words={identifier:'اكتب البريد كاملًا، أو الرقم مع رمز الدولة مثل +962.',credentials:'البريد أو الرقم أو كلمة المرور غير صحيحة.',limit:'محاولات كثيرة. انتظر عشر دقائق ثم أعد المحاولة.',owner:'هذا حساب إدارة، ولا يُحذف من هنا.'};
try{const p=f.password.value,l=await post('login',{identifier:f.identifier.value,password:p}),a=await l.json();if(!l.ok)throw a.error;
const d=await post('delete',{password:p},a.token);if(!d.ok)throw (await d.json()).error;f.remove();say.textContent='حُذف الحساب وكل بياناته من الخادم.'}
catch(x){say.textContent=words[x]||'لم يكتمل الحذف. أعد المحاولة أو راسلنا.';b.disabled=false}})`
const links=`<nav><a href="/privacy">سياسة الخصوصية</a><a href="/terms">شروط الاستخدام</a><a href="/delete-account">حذف الحساب</a><a href="/support">الدعم</a></nav>`
const contact=`<a href="mailto:${MAIL}">${MAIL}</a>`
const PAGES={
'/privacy':['سياسة الخصوصية','ما يحفظه تطبيق «وقتي ثمين»، ولماذا، وكيف تحذفه.',`<p>«وقتي ثمين» تطبيق قراءة من مبادرة وقتي ثمين، أحد مشاريع جمعية الارتقاء الخيرية في إربد، الأردن. لا إعلانات فيه، ولا يتتبّعك، ولا يبيع بياناتك.</p>
<h2>القراءة بلا حساب</h2><p>تستعمل التطبيق كله بلا حساب، عدا مجلس القراءة وآراء القرّاء. يبقى على جهازك وقت قراءتك وميولك فيها ومكتبتك ومقتطفاتك وملاحظاتك وملفاتك، ولا تصل إلينا. وإن أنشأت حسابًا انتقلت قراءتك إليه، وتبقى ملفاتك على جهازك.</p>
<h2>إن أنشأت حسابًا</h2><ul><li><b>الاسم</b> الذي تختاره، ويراه القرّاء مع ما تكتبه.</li><li><b>البريد أو رقم الهاتف</b> لتسجيل الدخول فقط. نحفظه مبهمًا لا مقروءًا، فلا نستطيع مراسلتك به.</li><li><b>كلمة المرور</b> لا تُحفظ، ويُحفظ أثر رياضي يُتحقق به منها.</li><li><b>مكتبتك</b> من كتب ووقت وصفحات ومقتطفات وملاحظات، وما أجبت به عن ميولك في القراءة، لتنتقل معك إلى أي جهاز.</li><li><b>مشاركاتك</b> في مجلس القراءة وآراء القرّاء، ونقاطك وإجاباتك، وما أبلغت عنه ومن حظرته.</li></ul>
<h2>«اسأل الكتب»</h2><p>يصل إلى خادمنا نص سؤالك، والصفحة أو العبارة إن سألت عنها، ورقم عشوائي للجهاز لا يدل عليك، نَعُدّ به أسئلة اليوم ونحذف العدّ بعد أسبوع. ونَعُدّ أيضًا أسئلة الشبكة الواحدة بأثر مبهم لعنوانها يتغيّر كل يوم ولا يُردّ إليها، منعًا لإساءة الاستعمال. تعالج السؤال نماذج ذكاء اصطناعي لدى Cloudflare. ونحفظ السؤال وجوابه مدة لا تزيد على خمسة أشهر لنخدم من يسأل مثله، بلا اسم ولا حساب ولا رقم جهاز. فلا تكتب في سؤالك أسماء الناس ولا أسرارهم.</p><p>إن أبلغت عن جواب وصلنا نص السؤال والجواب وسبب الإبلاغ وحدها.</p>
<h2>جهات أخرى</h2><ul><li><b>Cloudflare</b> تستضيف خوادمنا وتعالج أسئلة الكتب.</li><li><b>المكتبة الشاملة</b> يجلب التطبيق منها صفحات الكتب مباشرة، فيصلها عنوان اتصالك كأي موقع تزوره.</li><li><b>خدمة الإملاء في هاتفك</b> من Apple أو Google تحوّل صوتك إلى نص إن اخترت الإملاء، وقد تعالجه عبر الإنترنت. لا يصلنا الصوت.</li></ul>
<h2>الأذونات</h2><p>تذكير القراءة محلي على جهازك. في إصدار الآيفون 2.11 وما بعده يمكنك تفعيل إشعارات المجالس والردود والشكر ورسائل الإدارة. عند التفعيل نربط رمز إشعارات الجهاز بجلسة حسابك ونرسله إلى خدمة إشعارات آبل لإيصال التنبيهات فقط، دون تتبّع أو إعلانات. يمكنك تخصيصها أو تعطيلها من «حسابي ← الإشعارات». يُحذف الربط عند إيقافها مع الاتصال بالخادم أو إنهاء الجلسة، وتنتهي صلاحيته بانتهاء الجلسة. نحتفظ بسجل الإشعارات لمدة تصل إلى ٣٠ يومًا تقريبًا. أما الميكروفون فللإملاء، والحركة لقلب الساعة الرملية. كلها اختيارية، ويعمل التطبيق بدونها.</p>
<h2>الحفظ والحذف</h2><p>تبقى بيانات الحساب حتى تحذفه. الحذف من التطبيق (حسابي، ثم «احذف الحساب وبياناته») أو من <a href="/delete-account">صفحة حذف الحساب</a>، وهو فوري ونهائي ويشمل المكتبة والمشاركات والنقاط. وتمحو ما على الهاتف بحذف التطبيق.</p>
<h2>الأمان</h2><p>يجري الاتصال مشفّرًا. وتنتهي جلسة الدخول بعد ثلاثين يومًا.</p>
<h2>الأعمار</h2><p>التطبيق لمن أتم ثلاث عشرة سنة. ومن علم أن طفلًا دونها أنشأ حسابًا فليراسلنا لنحذفه.</p>
<h2>التعديل والتواصل</h2><p>إن تغيّر شيء مهم أعلنّاه في التطبيق وعدّلنا التاريخ هنا. للسؤال أو الشكوى: ${contact}.</p>`],
'/terms':['شروط الاستخدام','قواعد مجلس القراءة، وحدود أجوبة «اسأل الكتب».',`<p>باستعمالك التطبيق توافق على هذه الشروط.</p>
<h2>قواعد المجلس</h2><p>تكتب للقرّاء فوائد وآراء وردودًا يرونها باسمك. لا نتسامح مع محتوى مسيء ولا مع من يؤذي غيره. يُمنع:</p><ul><li>السبّ والتكفير والتحقير والتهديد والتحريض على الكراهية أو العنف.</li><li>كل ما فيه فحش أو إيحاء جنسي.</li><li>نشر بيانات الناس الخاصة، وانتحال شخصية غيرك.</li><li>الإعلانات والروابط والتكرار المزعج، ونشر ما لا تملك حق نشره.</li></ul>
<h2>الإبلاغ والحظر</h2><p>بجانب كل مشاركة زر للإبلاغ عنها وحظر كاتبها. ما أبلغت عنه يختفي عنك فورًا، ومن حظرته لا ترى ما يكتب ولا يرى ما تكتب. ويُخفى ما تكرر الإبلاغ عنه حتى تراجعه الإدارة. تراجع الإدارة البلاغات خلال أربع وعشرين ساعة، فتحذف المخالف وتوقف كاتبه عن الكتابة.</p>
<h2>«اسأل الكتب»</h2><p>يختار الذكاء الاصطناعي نصوصًا من الكتب والفتاوى المنشورة ويعرضها بلفظها مع مصادرها، وقد يخطئ في الاختيار. ما يعرضه للتعلّم والبحث، وليس فتوى في حالتك. ارجع إلى المصدر، واسأل أهل العلم فيما يخصك، ولا تعتمد عليه في طلاق أو ميراث أو دم أو علاج. وأبلغ عن أي جواب خاطئ من الزر الذي تحته.</p>
<h2>الكتب والحقوق</h2><p>نصوص الكتب من المكتبة الشاملة، والفتاوى من مواقعها المذكورة مع كل جواب. الحقوق لأصحابها، والتطبيق مجاني لا يبيعها. ومن رأى ما يمس حقه فليراسلنا على ${contact} لنراجعه ونزيله.</p>
<h2>حسابك</h2><p>احفظ كلمة مرورك، فلا يمكن استعادتها. لك أن تحذف حسابك متى شئت. وقد نوقف حسابًا يخالف هذه الشروط.</p>
<h2>التوافر</h2><p>نقدّم التطبيق كما هو، ونجتهد في دوامه وصحته، ولا نضمن أن يخلو من الانقطاع أو الخطأ.</p>`],
'/support':['الدعم','نساعدك في استعمال «وقتي ثمين».',`<p>راسلنا على ${contact}، أو في <a href="${CHANNEL}">قناة المبادرة</a>. اذكر نوع هاتفك وما حدث.</p>
<h2>أسئلة متكررة</h2><ul><li><b>كيف أقرأ بلا إنترنت؟</b> افتح صفحة الكتاب والمس «احفظ» بجانب «القراءة بلا إنترنت».</li><li><b>كم سؤالًا لي في اليوم؟</b> أربعة أسئلة. والسؤال الذي لم نجد جوابه لا يُحسب.</li><li><b>نسيت كلمة المرور.</b> لا نستطيع استعادتها لأننا لا نحفظ بريدك مقروءًا. ما على هاتفك يبقى، ويمكنك إنشاء حساب جديد.</li><li><b>أنتقل إلى هاتف جديد.</b> سجّل الدخول بالحساب نفسه، أو احفظ نسخة احتياطية من «حسابي» واستعدها هناك.</li><li><b>وجدت مشاركة مسيئة أو جوابًا خاطئًا.</b> المس زر الإبلاغ بجانبه.</li></ul>`],
'/delete-account':['حذف الحساب','تحذف حساب «وقتي ثمين» من هنا بلا حاجة إلى التطبيق.',`<p>يُحذف فورًا ونهائيًّا: الاسم وبيانات الدخول والمكتبة والوقت والمقتطفات والمشاركات والنقاط. لا نُبقي منها شيئًا.</p>
<form autocomplete="on"><div><label for="i">البريد أو رقم الهاتف مع رمز الدولة</label><input id="i" name="identifier" dir="ltr" autocomplete="username" required maxlength="254"></div><div><label for="p">كلمة المرور</label><input id="p" name="password" type="password" dir="ltr" autocomplete="current-password" required minlength="12" maxlength="128"></div>
<label class="check"><input type="checkbox" required><span>أفهم أن الحذف نهائي ولا رجوع عنه.</span></label><button>احذف حسابي</button></form><p id="say" role="status"></p>
<p><small>إن نسيت كلمة المرور فراسلنا من البريد المسجّل على ${contact}، واذكر الاسم الظاهر في الحساب.</small></p>`]
}
const sha=async s=>btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(s)))))
export async function page(path) {
  const key=path.replace(/\/+$/,'')||'/privacy', found=PAGES[key]
  if(!found) return new Response('not found',{status:404,headers:{'Content-Type':'text/plain','Cache-Control':'no-store'}})
  const [title,line,body]=found, form=key==='/delete-account'
  const html=`<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title} | وقتي ثمين</title><meta name="description" content="${line}"><style>${STYLE}</style></head><body><header><div class="in"><h1>${title}</h1><p>${line}</p></div></header><main><div class="in">${body}<p><small>آخر تعديل: ${DATE}</small></p>${links}</div></main>${form?`<script>${SCRIPT}</script>`:''}</body></html>`
  return new Response(html,{headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'public, max-age=600','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer','X-Frame-Options':'DENY',
    'Content-Security-Policy':`default-src 'none'; style-src 'sha256-${await sha(STYLE)}'; ${form?`script-src 'sha256-${await sha(SCRIPT)}'; connect-src 'self'; `:''}form-action 'none'; base-uri 'none'; frame-ancestors 'none'`}})
}
