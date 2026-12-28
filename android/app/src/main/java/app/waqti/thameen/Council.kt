package app.waqti.thameen

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.*
import androidx.lifecycle.compose.LifecycleResumeEffect
import kotlinx.coroutines.*
import org.json.JSONObject

private val red = Color(0xffB4483F)

@Composable
fun Connect() {
    val n = nav
    Tile {
        Head("انضم إلى القرّاء", 18)
        Txt("بحساب تنضم إلى مجلس القراءة وتكتب فوائدك، وتنتقل مكتبتك معك إلى أي هاتف.", 15, P.muted)
        Big("ادخل أو أنشئ حسابًا", I.Person) { n.ask("signin") }
    }
}

@Composable
fun Quiz() {
    val s = lib
    var quiz by remember { mutableStateOf<JSONObject?>(null) }
    var failed by remember { mutableStateOf(false) }
    var go by remember { mutableIntStateOf(0) }
    LaunchedEffect(go) { failed = false; try { quiz = request("quiz", token = s.token) } catch (e: CancellationException) { throw e } catch (_: Exception) { failed = true } }
    Section("سؤال اليوم")
    if (failed) Oops("تعذّر جلب السؤال") { go++ }
    val q = quiz ?: return
    val score = q.getInt("score")
    val options = q.getJSONArray("options")
    Tile {
        Head(q.getString("question"), 18, tall = 1.6f)
        (0 until options.length()).forEach { i ->
            val right = score >= 0 && i == q.getInt("correct")
            Row(fill.press(score < 0 && !s.busy) { s.runTask { quiz = request("quiz", obj("day" to q.getString("day"), "answer" to i), s.token) } }.background(if (right) P.cream else P.bg, RoundedCornerShape(16.dp)).padding(16.dp, 13.dp), verticalAlignment = Alignment.CenterVertically) {
                Txt(options.getString(i), 16, P.ink, right, Modifier.weight(1f))
                if (right) Icon(I.Check, null, tint = P.amber)
            }
        }
        Txt(if (score < 0) "محاولة واحدة في اليوم" else if (score > 0) "أصبت، لك عشر نقاط" else "لم تُصب اليوم. سؤال جديد غدًا.", 14, P.muted)
    }
    val board = arr(q.optJSONArray("board"))
    if (board.isNotEmpty()) Tile(gap = 12) {
        Txt("أعلى النقاط هذا الأسبوع", 16, P.ink, true)
        board.forEachIndexed { i, r ->
            Row(fill, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Box(Modifier.size(30.dp).then(if (i == 0) Modifier.background(goldLeaf, CircleShape) else Modifier.background(P.soft, CircleShape)), Alignment.Center) { Txt(ar(i + 1), 14, if (i == 0) P.night else P.link, true, tall = 1.2f) }
                Txt(r.getString("name"), 16, mod = Modifier.weight(1f), lines = 1)
                Txt(ar(r.getInt("points")), 15, P.link, true)
            }
        }
    }
}

@Composable
fun Feed(book: Book?) {
    val s = lib
    if (!s.logged) { Connect(); return }
    var posts by remember { mutableStateOf<List<JSONObject>?>(null) }
    var error by remember { mutableStateOf("") }
    var update by remember { mutableIntStateOf(0) }
    var body by rememberSaveable { mutableStateOf("") }
    var stars by rememberSaveable { mutableIntStateOf(0) }
    var confirm by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(update, s.owner) {
        error = ""
        try { posts = arr(request("posts" + (if (book != null) "?book=" + android.net.Uri.encode(book.id) else ""), token = s.token).getJSONArray("items")) }
        catch (e: CancellationException) { throw e } catch (e: Exception) { error = message(e) }
    }
    if (book != null) Tile {
        Txt("ما رأيك في الكتاب؟", 17, P.ink, true)
        Row { (1..5).forEach { i -> IconButton({ stars = if (stars == i) 0 else i }) { Icon(if (i <= stars) I.Star else I.StarBorder, "${ar(i)} من ٥", Modifier.size(30.dp), if (i <= stars) P.gold else P.muted) } } }
        Field(body, "اكتب رأيك أو فائدة منه", 600, multi = true) { body = it }
        Txt("يظهر اسمك وما تكتبه للقرّاء.", 13, P.muted)
        Big("انشر", I.Send, enabled = !s.busy && body.trim().length >= 3) {
            s.runTask {
                request("posts", obj("book" to book.id, "title" to book.title.take(150), "stars" to stars, "body" to body), s.token)
                body = ""; stars = 0; update++; s.notice = "نُشر رأيك"
            }
        }
    }
    if (error != "") Oops(error) { update++ }
    else if (posts == null) Wait("نجمع الآراء")
    else if (posts!!.isEmpty()) Txt(if (book != null) "لم يكتب أحد عن هذا الكتاب بعد." else "لا مشاركات بعد. افتح كتابًا واكتب أول رأي.", 15, P.muted)
    posts?.forEach { p ->
        Tile(gap = 6) {
            Row(fill, verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) { Txt(p.getString("name"), 16, P.ink, true); if (book == null) Txt(p.getString("title"), 13, P.link, lines = 1) }
                if (p.getInt("stars") > 0) Row { repeat(p.getInt("stars")) { Icon(I.Star, null, Modifier.size(17.dp), P.gold) } }
                Round(if (p.getInt("mine") == 1) I.DeleteOutline else I.Flag, if (p.getInt("mine") == 1) "احذف مشاركتي" else "أبلغ وأخفِ", P.muted, Color.Transparent, 42) { confirm = p }
            }
            Txt(p.getString("body"), 16)
        }
    }
    confirm?.let { p ->
        val mine = p.getInt("mine") == 1
        Sheet(if (mine) "احذف مشاركتك؟" else "أبلغ عن المشاركة وأخفها؟", { confirm = null }) {
            Big(if (mine) "احذف" else "أبلغ وأخفِ", enabled = !s.busy) { s.runTask { request(if (mine) "remove" else "report", obj("id" to p.getString("id")), s.token); confirm = null; update++ } }
            if (!mine) Big("احظر ${p.getString("name")}", kind = 1, enabled = !s.busy) { s.runTask { request("block", obj("post" to p.getString("id")), s.token); confirm = null; update++; s.notice = "لن ترى ما يكتبه بعد الآن، ولن يرى ما تكتب" } }
            Big("تراجع", kind = 1) { confirm = null }
        }
    }
}

// ================================================================ الحساب والإعدادات
@Composable
fun Account() {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    val put = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) s.runTask { withContext(Dispatchers.IO) { ctx.contentResolver.openOutputStream(uri)!!.use { it.write(s.export().toByteArray()) } }; s.notice = "حُفظت النسخة الاحتياطية" }
    }
    var back by remember { mutableStateOf<String?>(null) }
    val take = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) s.runTask { back = withContext(Dispatchers.IO) { ctx.contentResolver.openInputStream(uri)!!.bufferedReader().use { it.readText() } } }
    }
    val white = Color.White
    Page("", false, gap = 6, head = {
        Row(fill.padding(top = 2.dp, bottom = 16.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
            Box(Modifier.size(62.dp).background(P.night.copy(.5f), CircleShape).border(1.6.dp, goldLeaf, CircleShape), Alignment.Center) {
                if (s.logged) Head(s.name.trim().take(1), 26, P.honey, tall = 1.25f) else Icon(I.Person, null, Modifier.size(26.dp), P.honey)
            }
            Column(Modifier.weight(1f)) {
                Head(if (s.logged) s.name else "قارئ بلا حساب", 23, white, lines = 1)
                Txt(if (s.logged) s.status.ifBlank { "مكتبتك محفوظة في حسابك" } else "كل شيء محفوظ على هذا الهاتف", 13, white.copy(.84f))
            }
        }
        Row(fill.press { n.open("journey") }, Arrangement.SpaceBetween) {
            Fact(hours(s.allMinutes), "قرأت", color = white, quiet = white.copy(.76f)); Fact(ar(s.streak), unit(s.streak, "أيام متتابعة", "يومًا متتابعًا", "يوم متتابع"), color = white, quiet = white.copy(.76f))
            if (s.finished > 0) Fact(ar(s.finished), unit(s.finished, "كتب ختمتها", "كتابًا ختمته", "كتاب ختمته"), color = white, quiet = white.copy(.76f)) else Fact(ar(s.allPages), unit(s.allPages, "صفحات", "صفحة"), color = white, quiet = white.copy(.76f)); Fact(ar(s.grains), unit(s.grains, "حبّات", "حبّة"), color = P.honey, quiet = white.copy(.76f))
        }
    }) {
        if (s.conflict) Big("راجع التعارض", I.Info) { n.ask("conflict") }
        if (s.admin) Big("إدارة المبادرة", I.AdminPanelSettings, kind = 1) { n.open("admin") }
        if (!s.logged) Row(fill.press { n.ask("signin") }.background(P.cream, RoundedCornerShape(24.dp)).padding(horizontal = 17.dp, vertical = 14.dp).semantics(true) {}, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Box(Modifier.size(42.dp).background(goldLeaf, CircleShape), Alignment.Center) { Icon(I.Users, null, Modifier.size(20.dp), Color(0xff3A2903)) }
            Column(Modifier.weight(1f)) { Head("ادخل أو أنشئ حسابًا", 17); Txt("لتنتقل مكتبتك معك وتشارك في المجلس", 13, P.muted, lines = 2) }
            Icon(I.ChevronLeft, null, Modifier.size(17.dp), P.amber)
        }
        Section("مكتبتي")
        Group {
            Line(I.Insights, "رحلتي وأوسمتي", daysWord(s.streak).takeIf { s.streak > 0 }.orEmpty()) { n.open("journey") }
            Line(I.Shelf, "كتبي ورفوفي", ar(s.recent().size)) { n.open("shelf") }
            Line(I.FormatQuote, "مقتطفاتي", ar(s.quotes.size)) { n.open("quotes") }
            if (s.quotes.isNotEmpty()) Line(I.Cards, "مراجعة المقتطفات", s.due().size.let { if (it == 0) "" else ar(it) }) { n.open("review") }
            if (s.asks.isNotEmpty()) Line(I.History, "أسئلتي", ar(s.asks.size)) { n.open("asks") }
            Line(I.Users, "مجلس القراءة", "نقرأ معًا", last = true) { n.open("council") }
        }
        Section("زُرنا")
        Group { Line(I.Coffee, "ركوة ومحبرة", "المقهى والمكتبة", last = true) { n.open("rakwa") } }
        Section("القراءة")
        Group {
            Line(I.Goal, "وِردي اليومي", minutesWord(s.goal)) { n.ask("goal") }
            Line(I.Explore, "ميولي في القراءة", s.taste.likes.let { if (it.isEmpty()) "" else if (it.size == 1) likings[it.first()].title else if (it.size == 2) "مجالان" else ar(it.size) + " مجالات" }) { n.open("tastes") }
            Reminder()
            Toggle("صوت الورق عند التقليب", s.int("rustle", 1) == 1) { s.set("rustle", if (it) 1 else 0) }
        }
        Section("المظهر")
        Chips(listOf("نهاري", "ليلي", "مثل الهاتف"), listOf(1, 2, 0).indexOf(s.int("theme", 1))) { s.set("theme", listOf(1, 2, 0)[it]) }
        Section("بياناتي")
        Group {
            if (s.logged) Line(I.Sync, "زامن الآن") { s.runTask { s.sync() } }
            Line(I.Save, "احفظ نسخة احتياطية") { put.launch("waqti-${s.day}.json") }
            Line(I.Upload, "استعد من نسخة") { take.launch(arrayOf("application/json", "text/plain", "application/octet-stream")) }
            var size by remember { mutableLongStateOf(-1) }
            val scope = rememberCoroutineScope()
            LaunchedEffect(Unit) { size = withContext(Dispatchers.IO) { Shamela.size() } }
            Line(I.DeleteOutline, "امسح الكتب المنزّلة", if (size < 0) "…" else if (size < 1_000_000) "أقل من ١ م.ب" else ar(size / 1_000_000) + " م.ب", last = true) { scope.launch { withContext(Dispatchers.IO) { Shamela.clear() }; size = 0; s.notice = "مُسحت الصفحات، وبقي موضعك ومقتطفاتك" } }
        }
        Spacer(Modifier.height(8.dp))
        Group {
            if (s.logged) Line(I.Forum, "المحظورون") { n.open("blocks") }
            Line(I.Info, "عن وقتي ثمين", last = !s.logged) { n.open("about") }
            if (s.logged) Line(I.Logout, "تسجيل الخروج", last = s.admin) { s.runTask { s.leave(); n.go(0) } }
            if (s.logged && !s.admin) Line(I.DeleteOutline, "احذف الحساب وبياناته", "", red, red, last = true) { n.ask("delete") }
        }
    }
    back?.let { text ->
        Sheet("استعادة النسخة", { back = null }) {
            Txt("تحلّ النسخة محل كل ما على هذا الهاتف الآن: وقتك ومقتطفاتك ورفوفك.", 15)
            Big("استعد النسخة") { back = null; s.runTask { try { s.restore(text); s.notice = "عادت بياناتك" } catch (e: org.json.JSONException) { s.notice = "هذا الملف ليس نسخة من التطبيق" } } }
            Big("تراجع", kind = 1) { back = null }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Reminder() {
    val s = lib
    val ctx = LocalContext.current
    var pick by remember { mutableStateOf(false) }
    val at = Bell.time(ctx)
    var shown by remember { mutableIntStateOf(at) }
    // يُسأل الهاتف عند كل عودة: قد يُختار التذكير هنا وإشعارات التطبيق مغلقة في إعداداته
    var open by remember { mutableStateOf(Bell.allowed(ctx)) }
    var exact by remember { mutableStateOf(Bell.exact(ctx)) }
    var away by remember { mutableStateOf(false) }
    LifecycleResumeEffect(Unit) {
        open = Bell.allowed(ctx); exact = Bell.exact(ctx)
        if (away && open && shown < 0) pick = true
        away = false
        onPauseOrDispose { }
    }
    fun save(t: Int) { Bell.remind(ctx, t); shown = t }
    fun settings() { away = true; Bell.settings(ctx) }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        open = Bell.allowed(ctx)
        if (!ok) s.notice = "اسمح بالإشعارات من إعدادات الهاتف ليصلك التذكير" else if (shown < 0) pick = true
    }
    Toggle(if (shown < 0) "ذكّرني بوِردي" else "تذكير كل يوم ${ar("%d:%02d".format(java.util.Locale.ROOT, shown / 60, shown % 60))}", shown >= 0 && open) { on ->
        if (!on) save(-1)
        else if (open) pick = true
        else if (Bell.mayAsk(ctx, true)) { Bell.asked(ctx); ask.launch(Bell.PERMIT) }
        else settings()
    }
    if (shown >= 0 && !open) Line(I.Info, "الإشعارات مغلقة، فلن يصلك التذكير", "افتحها", last = true) { settings() }
    if (pick) Sheet("متى نذكّرك؟", { pick = false }) {
        val t = rememberTimePickerState(if (shown >= 0) shown / 60 else 20, if (shown >= 0) shown % 60 else 0, true)
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) { Box(fill, Alignment.Center) { TimeInput(t) } }
        Txt("تذكير واحد، ولا يصلك وأنت تقرأ، ولا إن كنت أتممت وِردك.", 14, P.muted)
        if (!exact) Txt("قد يتأخر عن موعده. المس هنا ليصلك في وقته.", 14, P.link, mod = Modifier.press { Bell.punctual(ctx) }.padding(vertical = 4.dp))
        if (Bell.stopped(ctx)) Txt("هاتفك قد يوقف التطبيقات ليوفّر البطارية فلا يصل التذكير. المس هنا، ثم افتح «البطارية» واسمح لوقتي ثمين بالعمل في الخلفية.", 14, P.link, mod = Modifier.press { Bell.page(ctx) }.padding(vertical = 4.dp))
        Big("اعتمد") { save(t.hour * 60 + t.minute); pick = false }
    }
}

/** الدخول من أي مكان، ثم يعود القارئ إلى ما كان فيه. */
@Composable
fun SignInSheet() {
    val s = lib
    val n = nav
    LaunchedEffect(s.logged) { if (s.logged) { n.sheet = null; s.notice = "أهلًا بك يا " + s.name } }
    Sheet("حساب للقراءة معًا", { n.sheet = null }) { SignIn() }
}

@Composable
private fun SignIn() {
    val s = lib
    val n = nav
    var register by rememberSaveable { mutableStateOf(false) }
    var phone by rememberSaveable { mutableStateOf(false) }
    var name by rememberSaveable { mutableStateOf("") }
    var identifier by rememberSaveable { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    Txt("تقرأ بلا حساب كما تشاء. وبالحساب تشارك في المجلس، وتنتقل مكتبتك معك، ومنها ما قرأته هنا.", 14, P.muted)
    Tile {
        Chips(listOf("تسجيل الدخول", "حساب جديد"), if (register) 1 else 0) { register = it == 1 }
        if (register) Field(name, "الاسم الذي يراه القرّاء", 32) { name = it }
        Field(identifier, if (phone) "الرقم مع رمز الدولة ‎+962" else "البريد الإلكتروني", keyboard = if (phone) KeyboardType.Phone else KeyboardType.Email) { identifier = it }
        Txt(if (phone) "استخدم البريد بدلًا منه" else "استخدم رقم الهاتف بدلًا منه", 14, P.link, true, Modifier.press { phone = !phone; identifier = "" }.padding(vertical = 4.dp))
        Field(password, "كلمة المرور، ١٢ حرفًا على الأقل", 128, secret = true) { password = it }
        if (register) {
            val browser = LocalUriHandler.current
            Txt("احفظ كلمة المرور جيدًا، فلا يمكن استعادتها.", 14, P.muted)
            Txt("بإنشاء الحساب توافق على شروط الاستخدام وقواعد المجلس، ولا مكان فيه للإساءة.", 13, P.muted)
            Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) { Txt("الشروط والقواعد", 14, P.link, true, Modifier.press { browser.openUri(PAGES + "terms") }.padding(vertical = 4.dp)); Txt("سياسة الخصوصية", 14, P.link, true, Modifier.press { browser.openUri(PAGES + "privacy") }.padding(vertical = 4.dp)) }
        }
        Big(if (register) "أنشئ الحساب" else "ادخل", enabled = !s.busy && identifier.isNotBlank() && password.trim().length >= 12 && (!register || name.trim().length > 1)) {
            s.runTask { s.auth(if (register) "register" else "login", obj("identifier" to identifier, "name" to name, "password" to password)); password = "" }
        }
    }
}

@Composable
fun DeleteSheet() {
    val n = nav
    val s = lib
    var pwd by remember { mutableStateOf("") }
    Sheet("حذف الحساب نهائيًّا", { n.sheet = null }) {
        Txt("تُحذف مكتبة الحساب ومشاركاته ونقاطه من الخادم ومن هذا الهاتف، ولا يمكن استرجاعها.", 16)
        Field(pwd, "كلمة المرور", 128, secret = true) { pwd = it }
        Big("احذف نهائيًّا", enabled = pwd.isNotBlank() && !s.busy) { s.runTask { s.leave(pwd); n.go(0) } }
    }
}

@Composable
fun ConflictSheet() {
    val n = nav
    val s = lib
    Sheet("نسختان مختلفتان", { n.sheet = null }) {
        Txt("على الخادم نسخة أحدث من هاتف آخر. إن أخذتها استُبدل بها ما على هذا الهاتف ولم يُرفع بعد.", 16)
        Big("خذ نسخة الخادم") { s.runTask { s.sync(true); n.sheet = null } }
        Big("أبقِ نسخة هذا الهاتف", kind = 1) { n.sheet = null }
    }
}

/** الصفحات العامة: السياسة والشروط والدعم وحذف الحساب. */
const val PAGES = "https://waqti.alerteqaa.org/"

/** من حظره القارئ، ليرفع الحظر عنه إن شاء. */
@Composable
fun Blocks() {
    val s = lib
    var list by remember { mutableStateOf<List<JSONObject>?>(null) }
    var error by remember { mutableStateOf("") }
    var go by remember { mutableIntStateOf(0) }
    LaunchedEffect(go) { error = ""; try { list = arr(request("blocks", null, s.token).optJSONArray("items")) } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { error = message(e) } }
    Page("المحظورون") {
        Txt("لا ترى ما يكتبه من حظرته، ولا يرى ما تكتب.", 15, P.muted)
        if (error != "") Oops(error) { go++ }
        else if (list == null) Wait("نقرأ القائمة")
        else if (list!!.isEmpty()) Txt("لم تحظر أحدًا.", 16)
        list?.forEach { x -> Tile { Row(fill, verticalAlignment = Alignment.CenterVertically) { Txt(x.getString("name"), 16, P.ink, true, Modifier.weight(1f)); Txt("ارفع الحظر", 14, P.link, true, Modifier.press(!s.busy) { s.runTask { request("unblock", obj("id" to x.getString("id")), s.token); go++ } }.padding(8.dp)) } } }
    }
}

@Composable
fun About() {
    val browser = LocalUriHandler.current
    val n = nav
    Page("عن وقتي ثمين") {
        Box(fill.clip(round).background(Color.White).padding(6.dp), Alignment.Center) { Image(painterResource(R.drawable.brand), "شعار وقتي ثمين", Modifier.size(190.dp)) }
        Txt("مبادرة قراءة انطلقت عام ٢٠٢٠ مع ركوة ومحبرة، برعاية جمعية الارتقاء الخيرية في إربد. يجتمع القرّاء على كتاب واحد، ويقسّمونه أورادًا، ويتبادلون ما استوقفهم حتى يُختم.", 16, tall = 1.8f)
        RakwaCard()
        Tile {
            Head("مصدر الكتب", 18)
            Txt("نصوص الكتب من المكتبة الشاملة، وهو مشروع مجاني لا يهدف للربح. يجلب التطبيق الصفحة التي تفتحها من موقعه ويحفظها على هاتفك. الحقوق لأصحابها، وترقيم الصفحات كما في الشاملة.", 15, P.muted)
            Big("موقع المكتبة الشاملة", I.OpenInNew, kind = 1) { browser.openUri(Shamela.SITE) }
            Big("ادعم الشاملة", I.Favorite, kind = 1) { browser.openUri(Shamela.SITE + "page/contribute") }
        }
        Tile {
            Head("اسأل الكتب", 18)
            Txt("يختار الذكاء الاصطناعي نصوصًا من كتب المكتبة الشاملة والفتاوى المنشورة، ويعرضها بلفظها مع مصادرها. وفي أدوات الصفحة، كالشرح والتلخيص، يصوغ الجواب من نصوصها وحدها. وقد يخطئ، فارجع إلى الموضع. يُرسل سؤالك ونص الصفحة التي تسأل عنها إلى خادم التطبيق ومزوّد النموذج، بلا اسمك ولا حسابك. لا تكتب في السؤال ما يخصّك.", 15, P.muted)
        }
        Tile {
            Head("الخطوط", 18)
            Txt("خط المملكة ونسخ عثمان طه من مجمع الملك فهد لطباعة المصحف الشريف، وIBM Plex Sans Arabic وNoto Naskh وScheherazade New برخصة الخطوط المفتوحة.", 15, P.muted)
        }
        Big("شاهد التعريف", I.PlayCircle, kind = 1) { n.open("intro") }
        Big("قناة المبادرة", I.OpenInNew) { browser.openUri(CHANNEL) }
        Big("أرشيف المبادرة في جمعية الارتقاء", I.History, kind = 1) { browser.openUri("https://alerteqaa.org/archive/p-waqti-thameen") }
        Column {
            Line(I.Lock, "سياسة الخصوصية") { browser.openUri(PAGES + "privacy") }
            Line(I.Forum, "شروط الاستخدام وقواعد المجلس") { browser.openUri(PAGES + "terms") }
            Line(I.Info, "الدعم والتواصل") { browser.openUri(PAGES + "support") }
        }
        Txt("متابعة الأوراد هنا لا تسجّلك في سحوبات الجمعية.", 14, P.muted)
    }
}
