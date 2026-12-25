package app.waqti.thameen

import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import org.json.JSONObject
import java.time.LocalDate
import kotlin.math.*

/**
 * مجلس القراءة: كتاب واحد تختاره الإدارة، يقرؤه الجميع أورادًا.
 * لكل ورد ثلاث خطوات: تقرأ، ثم تجيب عن سؤاله، ثم تكتب فائدتك وترى فوائد من قرؤوه.
 */
@Immutable
class Circle(val j: JSONObject) {
    class Day(val day: LocalDate, val from: Int, val to: Int)
    class Mine(val answered: Boolean, val wrote: Boolean)
    val id: String = j.optString("id")
    val title: String = j.optString("title")
    val author: String = j.optString("author")
    val prompt: String = j.optString("prompt").takeIf { it != "null" }.orEmpty()
    val days = arr(j.optJSONArray("days")).map { Day(LocalDate.parse(it.getString("day")), it.getInt("from"), it.getInt("to")) }
    val joined = j.optBoolean("joined")
    val members = j.optInt("members")
    val points = j.optInt("points")
    val rank = j.optInt("rank")
    val done = arr(j.optJSONArray("done")).associate { it.getInt("part") to Mine(!it.isNull("choice"), it.optInt("wrote") > 0) }
    val board = arr(j.optJSONArray("board"))
    val next: JSONObject? = j.optJSONObject("next")
    val live get() = days.isNotEmpty()
    private val source: String = j.optString("pdf_id").takeIf { it != "null" }.orEmpty()
    /** الكتاب كما يُفتح في القارئ، أو لا شيء إن كان ورقيًّا. */
    val book: Book? get() = when {
        source.startsWith("sh-") -> Shamela.book(source) ?: Book(source, title, author)
        source.startsWith("pdf-") || source.startsWith("txt-") -> Book(source, title, author, topic = "كتاب المجلس")
        else -> null
    }
    /** غلاف المجلس فيروزي دائمًا. */
    val cover get() = Book(id, title, author)
    val mine get() = done.size
    val whole get() = live && mine == days.size
    /** ما اجتمع من أوراد القرّاء من مجموع ما ينتظرهم: رمل ساعة المجلس. */
    val together: Float get() = if (members == 0 || !live) 0f else arr(j.optJSONArray("wards")).sumOf { it.optInt("n") }.toFloat() / (members * days.size)
    fun begun(today: LocalDate) = live && !days.first().day.isAfter(today)
    fun over(today: LocalDate) = live && days.last().day.isBefore(today)
    /** الورد التالي لك إن حلّ يومه. */
    fun due(today: LocalDate) = mine.takeIf { it < days.size && !days[it].day.isAfter(today) }
}

/** ورد مفتوح في القارئ: يعرف القارئ أين ينتهي فيدعوك إلى إتمامه. */
class Ward(val circle: String, val book: String, val part: Int, val from: Int, val to: Int)

private val ordinals = listOf("الأول", "الثاني", "الثالث", "الرابع", "الخامس", "السادس", "السابع", "الثامن", "التاسع", "العاشر")
fun wardName(i: Int) = "الورد " + (ordinals.getOrNull(i) ?: ar(i + 1))
private val week = listOf("الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت", "الأحد")
fun dayName(d: LocalDate) = week[d.dayOfWeek.value - 1]
fun dateSaid(d: LocalDate) = "${dayName(d)} ${ar(d.dayOfMonth)} ${monthName(d.toString()).substringBeforeLast(' ')}"
private fun membersWord(n: Int) = when { n == 0 -> "لم ينضم أحد بعد"; n == 1 -> "قارئ واحد"; n == 2 -> "قارئان"; n in 3..10 -> "${ar(n)} قرّاء"; else -> "${ar(n)} قارئًا" }
fun pointsWord(n: Int) = when { n == 1 -> "نقطة"; n == 2 -> "نقطتان"; else -> ar(n) + " " + unit(n, "نقاط", "نقطة") }

// ================================================================ حبّات النقاط
/** نقاط جديدة: حبّات ذهب تنطلق من الوسط وتهبط، والرقم بينها. */
@Composable
fun Gained() {
    val s = lib
    val n = s.gain
    if (n <= 0) return
    val p = remember(n, s.gainTurn) { Animatable(0f) }
    val touch = LocalHapticFeedback.current
    LaunchedEffect(n, s.gainTurn) { touch.performHapticFeedback(HapticFeedbackType.LongPress); p.animateTo(1f, tween(1700, easing = LinearEasing)); s.gain = 0 }
    val seeds = remember { java.util.Random(3).let { r -> FloatArray(220) { r.nextFloat() } } }
    Box(Modifier.fillMaxSize().clearAndSetSemantics { liveRegion = LiveRegionMode.Polite; contentDescription = "كسبت ${pointsWord(n)}" }, Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val t = p.value * 1.7f
            val w = size.width; val h = size.height
            for (i in 0 until 110) {
                val a = seeds[i] * 2 * PI.toFloat(); val v = (.25f + seeds[i + 110] * .75f) * w * .95f
                val x = w / 2 + cos(a) * v * (1 - exp(-t * 2.4f)) / 2.4f
                val y = h * .42f + sin(a) * v * (1 - exp(-t * 2.4f)) / 2.4f + 520f * density / 3 * t * t * .5f
                drawCircle(if (i % 3 == 0) P.honey else P.gold, (1.6f + seeds[(i * 3) % 220] * 2.4f) * density, Offset(x, y), (1.25f - t * .8f).coerceIn(0f, 1f))
            }
        }
        Box(Modifier.offset(y = (-60).dp).graphicsLayer { val v = p.value; alpha = if (v < .75f) 1f else (1 - v) * 4; val k = if (v < .14f) v / .14f else 1f; scaleX = .6f + .4f * k; scaleY = scaleX }.shadow(22.dp, CircleShape, ambientColor = P.night, spotColor = P.night).background(goldLeaf, CircleShape).padding(horizontal = 26.dp, vertical = 12.dp)) { Head("+${pointsWord(n)}", 24, Color(0xff3A2903)) }
    }
}

// ================================================================ الكتاب: يُنزَّل مرة ثم يُقرأ بلا إنترنت
@Composable
private fun opener(c: Circle): Pair<Float, (Int) -> Unit> {
    val s = lib
    val n = nav
    val scope = rememberCoroutineScope()
    var got by remember { mutableFloatStateOf(-1f) }
    return got to { part ->
        val b = c.book
        val d = c.days[part]
        fun go() { s.ward = Ward(c.id, b!!.id, part, d.from, d.to); val at = s.int("pos-" + b.id, -1); n.read(b, if (at in d.from - 1..d.to - 1) at else d.from - 1) }
        if (b != null && got < 0f) {
            if (!b.local || s.file(b).exists()) go()
            else scope.launch {
                got = 0f
                try { s.fetchBook(c.id, b) { got = it }; go() } catch (e: CancellationException) { throw e } catch (e: Exception) { s.notice = message(e) } finally { got = -1f }
            }
        }
    }
}

// ================================================================ صفحة المجلس
@Composable
fun Council() {
    val s = lib
    val n = nav
    var error by remember { mutableStateOf("") }
    var go by remember { mutableIntStateOf(0) }
    var how by remember { mutableStateOf(false) }
    var leave by remember { mutableStateOf(false) }
    LaunchedEffect(go, s.owner) { error = ""; try { s.loadCircle() } catch (e: CancellationException) { throw e } catch (e: Exception) { error = message(e) } }
    val c = s.circle
    val today = s.day
    val t by seconds(c != null)
    val white = Color.White
    Page("مجلس القراءة", extra = { if (c != null) Round(I.Info, "كيف تُحسب النقاط؟", white, white.copy(.13f)) { how = true } }, gap = 20, head = if (c == null) null else {
        {
            Row(fill.padding(top = 10.dp), Arrangement.spacedBy(18.dp), Alignment.CenterVertically) {
                Canvas(Modifier.size(112.dp, 181.dp).semantics { contentDescription = "ساعة المجلس: أتم القرّاء ${ar((c.together * 100).roundToInt())} بالمئة من الأوراد" }) { hourglass(glasses[0], c.together, t, c.begun(today) && c.together < 1f, 0f, 1f) }
                Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
                    Head(c.title, 24, white, lines = 3, tall = 1.45f)
                    Txt(c.author, 14, white.copy(.86f), lines = 1)
                    Txt("${dateSaid(c.days.first().day)} – ${dateSaid(c.days.last().day)}", 13, P.honey)
                    Txt(membersWord(c.members), 13, white.copy(.86f))
                    if (c.begun(today) && c.members > 0) Txt("نزل من ساعتكم ${ar((c.together * 100).roundToInt())}٪", 13, white.copy(.86f))
                }
            }
        }
    }) {
        when {
            c == null && error.isNotEmpty() -> Oops(error) { go++ }
            c == null && !s.circleKnown -> Wait("نفتح المجلس")
            c == null -> {
                Head("لا مجلس منعقدًا الآن", 21)
                Txt("حين تختار الإدارة كتابًا جديدًا يظهر هنا، ويُقسَّم أورادًا نقرؤها معًا.", 15, P.muted)
                if (s.admin) Big("اختر كتاب المجلس", I.Add) { n.open("admin", arg = 1) }
                HowWeRead()
                if (s.logged) Quiz() else Connect()
            }
            else -> Inside(c, today, { go++ }) { leave = true }
        }
    }
    if (how) Sheet("كيف تُحسب النقاط؟", { how = false }) {
        listOf("تتمّ الورد" to 10, "تتمّه في يومه" to 5, "تصيب في سؤال الورد" to 10, "تجيب ولا تصيب" to 2, "تكتب أول فائدة على الورد" to 5, "ينتفع قارئ بفائدتك" to 1, "تختم الكتاب" to 50).forEach { (a, p) ->
            Row(fill.padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically) { Txt(a, 15, mod = Modifier.weight(1f)); Head("+${ar(p)}", 17, P.amber) }
        }
        Txt("سؤال الورد يصوغه ذكاء اصطناعي من صفحاته، وله محاولة واحدة.", 13, P.muted)
    }
    if (leave && c != null) Sheet("تغادر المجلس؟", { leave = false }) {
        Txt("تُحذف نقاطك وفوائدك من هذا المجلس، ولا يمكن استعادتها.", 15)
        Big("غادر المجلس", enabled = !s.busy) { s.runTask { request("majlis/leave", obj("id" to c.id), s.token); leave = false; s.loadCircle() } }
        Big("ابقَ", kind = 1) { leave = false }
    }
}

private val together = listOf("كتاب واحد" to "تختاره الإدارة، ويُقسَّم أورادًا قصيرة بأيامها.", "وِردك كل يوم" to "تقرؤه متى شئت من يومك، وتسجّل إتمامه.",
    "سؤال وفائدة" to "تجيب عن سؤال الورد، وتكتب ما بقي معك، وتقرأ فوائد غيرك.", "شهادة إتمام" to "لمن ختم الكتاب مع المجلس.")

/** قبل أن ينعقد مجلس: ما الذي ينتظر القارئ فيه. */
@Composable
private fun HowWeRead() = Column(fill.background(P.card, RoundedCornerShape(24.dp)).padding(horizontal = 18.dp, vertical = 18.dp), Arrangement.spacedBy(16.dp)) {
    Head("كيف نقرأ معًا؟", 18)
    together.forEachIndexed { i, (title, line) ->
        Row(fill, Arrangement.spacedBy(14.dp)) {
            Box(Modifier.size(30.dp).border(1.2.dp, P.gold, CircleShape), Alignment.Center) { Head(ar(i + 1), 14, P.amber, tall = 1.15f) }
            Column(Modifier.weight(1f)) { Txt(title, 16, P.ink, true, tall = 1.5f); Txt(line, 14, P.muted, tall = 1.6f) }
        }
    }
}

@Composable
private fun Inside(c: Circle, today: LocalDate, again: () -> Unit, leave: () -> Unit) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    val (got, open) = opener(c)
    if (c.prompt.isNotBlank()) Column(fill.background(P.cream, RoundedCornerShape(20.dp)).padding(horizontal = 18.dp, vertical = 13.dp)) { Txt("كلمة المجلس", 12, P.amber, true); Txt(c.prompt, 15, tall = 1.7f) }
    if (!s.logged) { Connect(); Path(c, today) {}; return }
    if (!c.joined) {
        Column(fill, Arrangement.spacedBy(10.dp)) {
            Big("انضم إلى المجلس", I.Users, kind = 2, enabled = !s.busy) { s.runTask { request("majlis/join", obj("id" to c.id), s.token); s.loadCircle(); s.notice = "أهلًا بك في المجلس" } }
            Txt("يظهر اسمك وفوائدك ونقاطك لأعضاء المجلس.", 13, P.muted, center = true, mod = fill)
        }
        Path(c, today) {}
        return
    }
    val due = c.due(today)
    when {
        c.whole -> Column(fill.clip(RoundedCornerShape(26.dp)).dial(.5f, 60.dp, 0f, 16.dp, 34).border(1.5.dp, goldLeaf, RoundedCornerShape(26.dp)).padding(22.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
            Icon(I.WorkspacePremium, null, Modifier.size(38.dp), P.honey)
            Head("أتممت المجلس", 26, Color.White, center = true)
            Txt("${pointsWord(c.points)}، وترتيبك ${ar(c.rank)} من ${ar(c.members)}", 14, Color.White.copy(.88f), center = true)
            Big("شارك شهادتك", I.Share, kind = 2) { shareDiploma(ctx, s.name, c.title, c.author, c.points, c.days.size) }
        }
        due != null -> {
            val d = c.days[due]
            val late = d.day.isBefore(today)
            Column(fill.clip(RoundedCornerShape(26.dp)).dial(.12f, 40.dp, 0f, 16.dp, 34).border(1.5.dp, goldLeaf, RoundedCornerShape(26.dp)).padding(horizontal = 20.dp, vertical = 18.dp), Arrangement.spacedBy(5.dp)) {
                Txt(if (late) "فاتك يومه، وما زال ينتظرك" else "وِرد اليوم", 13, P.honey)
                Head(wardName(due), 25, Color.White)
                Txt("من صفحة ${ar(d.from)} إلى ${ar(d.to)}، ${pagesWord(d.to - d.from + 1)}", 14, Color.White.copy(.88f))
                Spacer(Modifier.height(8.dp))
                if (c.book != null) Big(if (got >= 0f) "ننزّل الكتاب ${ar((got * 100).roundToInt())}٪" else "اقرأ الورد", I.AutoStories, kind = 2) { open(due) }
                if (c.book == null) { Txt("اقرأه من نسختك الورقية، ثم سجّل إتمامه.", 14, Color.White.copy(.88f)); Big("أتممت الورد", I.Check, kind = 2, enabled = !s.busy) { s.runTask { s.finishWard(c.id, due); n.open("ward", arg = due) } } }
                else Box(fill.press(!s.busy) { s.runTask { s.finishWard(c.id, due); n.open("ward", arg = due) } }.padding(vertical = 9.dp), Alignment.Center) { Txt("قرأته، سجّل إتمامه", 14, Color.White, true) }
            }
        }
        !c.begun(today) -> { val k = (c.days.first().day.toEpochDay() - today.toEpochDay()).toInt(); Head(if (k == 1) "يبدأ المجلس غدًا" else "يبدأ المجلس بعد ${daysWord(k)}", 21) }
        else -> Column { Head("أتممت ورد اليوم", 21); Txt("${wardName(c.mine)} يُفتح ${dateSaid(c.days[c.mine].day)}.", 14, P.muted) }
    }
    val left = c.done.entries.filter { !it.value.answered || !it.value.wrote }.map { it.key }.maxOrNull()
    if (left != null) Line(I.Quiz, if (!c.done[left]!!.answered) "أجب عن سؤال ${wardName(left)}" else "اكتب فائدتك من ${wardName(left)}", "+${ar(if (!c.done[left]!!.answered) 10 else 5)}") { n.open("ward", arg = left) }
    Path(c, today) { n.open("ward", arg = it) }
    Facts(ar(c.points) to "نقاطك", (if (c.points > 0) ar(c.rank) else "—") to "ترتيبك", "${ar(c.mine)} من ${ar(c.days.size)}" to "أورادك")
    if (c.board.isNotEmpty()) Column(fill) {
        Section("أهل المجلس")
        c.board.forEachIndexed { i, r ->
            val me = r.optInt("me") == 1
            Row(fill.then(if (me) Modifier.background(P.cream, RoundedCornerShape(16.dp)) else Modifier).padding(horizontal = if (me) 12.dp else 0.dp, vertical = 9.dp), Arrangement.spacedBy(13.dp), Alignment.CenterVertically) {
                Box(Modifier.size(32.dp).background(if (i < 3) goldLeaf else SolidColor(P.soft), CircleShape), Alignment.Center) { Txt(ar(i + 1), 14, if (i < 3) Color(0xff3A2903) else P.link, true, tall = 1.2f) }
                Column(Modifier.weight(1f)) { Txt(r.optString("name") + if (me) "، أنت" else "", 15, bold = me, lines = 1); Txt("${ar(r.optInt("wards"))} من ${ar(c.days.size)} أوراد", 12, P.muted, tall = 1.4f) }
                Head(ar(r.optInt("points")), 18, P.amber)
            }
        }
    }
    if (c.mine > 0) { Section("مراجعات الكتاب"); Feed(c.cover) }
    c.next?.let { Txt("ثم نقرأ «${it.optString("title")}» من ${dateSaid(LocalDate.parse(it.getString("start")))}", 14, P.muted) }
    if (s.admin) Line(I.AdminPanelSettings, "إدارة هذا المجلس") { n.open("desk", text = c.id) }
    Txt("غادر المجلس", 13, P.muted, mod = Modifier.press(act = leave).padding(vertical = 8.dp))
}

/** طريق الأوراد: حبّات منظومة، ما أتممته ذهب، ويومك مطوّق. */
@Composable
private fun Path(c: Circle, today: LocalDate, open: (Int) -> Unit) {
    val at = c.mine.coerceAtMost(c.days.lastIndex)
    val list = rememberLazyListState((at - 2).coerceAtLeast(0))
    val line = P.line
    LazyRow(fill.layoutWide(20.dp), list, contentPadding = PaddingValues(horizontal = 20.dp)) {
        items(c.days.size) { i ->
            val done = i in c.done
            val now = c.days[i].day == today
            Column(Modifier.width(62.dp).drawBehind {
                val y = 23.dp.toPx(); val mid = size.width / 2
                val a = if (done) P.gold else line; val b = if (i + 1 in c.done) P.gold else line
                if (i > 0) drawLine(a, Offset(size.width, y), Offset(mid, y), 2.5.dp.toPx())
                if (i < c.days.lastIndex) drawLine(b, Offset(mid, y), Offset(0f, y), 2.5.dp.toPx())
            }.press(done) { open(i) }.semantics(true) { contentDescription = "${wardName(i)}، ${dateSaid(c.days[i].day)}${if (done) "، أتممته" else ""}" }, Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
                Box(Modifier.size(46.dp).background(P.bg, CircleShape).padding(3.dp).then(if (now) Modifier.border(2.dp, P.teal, CircleShape).padding(3.dp) else Modifier).background(if (done) goldLeaf else SolidColor(P.soft), CircleShape), Alignment.Center) {
                    if (done) Icon(I.Check, null, Modifier.size(19.dp), Color(0xff3A2903)) else Txt(ar(i + 1), 14, if (c.days[i].day.isAfter(today)) P.muted else P.link, true, tall = 1.2f)
                }
                Txt(if (now) "اليوم" else "${ar(c.days[i].day.dayOfMonth)}/${ar(c.days[i].day.monthValue)}", 11, if (now) P.link else P.muted, now, lines = 1, tall = 1.3f)
            }
        }
    }
}

// ================================================================ صفحة الورد: سؤاله ثم فوائده
@Composable
fun WardPage(part: Int) {
    val s = lib
    val n = nav
    val c = s.circle
    var data by remember { mutableStateOf(s.wards[part]) }
    var error by remember { mutableStateOf("") }
    var go by remember { mutableIntStateOf(0) }
    var body by rememberSaveable { mutableStateOf("") }
    var replying by remember { mutableStateOf<JSONObject?>(null) }
    var flag by remember { mutableStateOf<JSONObject?>(null) }
    fun keep(j: JSONObject) { data = j; s.wards[part] = j }
    LaunchedEffect(go, c?.id) {
        if (c == null || !s.logged) return@LaunchedEffect
        error = ""
        try {
            val j = request("majlis/ward?id=${c.id}&part=$part", token = s.token); keep(j)
            // لم يُجهَّز سؤال هذا الورد: يُطلب الآن، فيخدم كل من يأتي بعدك
            if (j.optBoolean("pending")) { val q = request("majlis/ask", obj("id" to c.id, "part" to part), s.token, 90000); keep(JSONObject(j.toString()).put("question", q.opt("question")).put("pending", false)) }
        } catch (e: CancellationException) { throw e } catch (e: Exception) { if (data == null) error = message(e) else data?.takeIf { it.optBoolean("pending") }?.let { keep(JSONObject(it.toString()).put("pending", false)) } }
    }
    val d = c?.days?.getOrNull(part)
    Page(wardName(part), line = if (c != null && d != null) "${c.title}، من صفحة ${ar(d.from)} إلى ${ar(d.to)}" else "", gap = 18) {
        val j = data
        if (c == null || error.isNotEmpty()) { Oops(error.ifBlank { "تعذّر فتح المجلس" }) { go++ }; return@Page }
        if (j == null) { Wait("نجمع فوائد القرّاء"); return@Page }
        if (j.optBoolean("locked")) { Head("أتمّ الورد أولًا", 20); Txt("تُفتح فوائد القرّاء وسؤال الورد بعد أن تقرأه.", 15, P.muted); return@Page }
        val q = j.optJSONObject("question")
        if (q != null) Question(q, !s.busy) { i -> s.runTask { val r = request("majlis/answer", obj("id" to c.id, "part" to part, "choice" to i), s.token); keep(JSONObject(j.toString()).put("question", r.getJSONObject("question"))); s.earn(r.optInt("gained")); s.loadCircle() } }
        else if (j.optBoolean("pending")) Row(fill.background(P.card, round).padding(18.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Cased(58, 58, 29) { TurningGlass(Modifier.size(26.dp, 42.dp)) }; Txt("نصوغ سؤال هذا الورد من صفحاته", 15, mod = Modifier.weight(1f)) }

        val items = arr(j.optJSONArray("items"))
        Section("ماذا بقي معك من هذا الورد؟")
        Field(body, "فائدة، أو خاطرة، أو سؤال للقرّاء", 700, multi = true) { body = it }
        AnimatedVisibility(body.trim().length >= 3) {
            Big("انشرها في المجلس", I.Feather, enabled = !s.busy) { s.runTask { val r = request("majlis/benefit", obj("id" to c.id, "part" to part, "body" to body.trim()), s.token); body = ""; go++; s.earn(r.optInt("gained")); s.loadCircle() } }
        }
        Section(if (items.isEmpty()) "كن أول من يكتب" else "فوائد القرّاء")
        items.forEach { x -> key(x.getString("id")) { Benefit(x, { replying = x }, { flag = it }) { on ->
            val fresh = JSONObject(j.toString()); arr(fresh.getJSONArray("items")).first { it.getString("id") == x.getString("id") }.put("thanked", if (on) 1 else 0).put("thanks", x.optInt("thanks") + if (on) 1 else -1); keep(fresh)
            s.quiet { request("majlis/thank", obj("benefit" to x.getString("id"), "on" to on), s.token) }
        } } }
    }
    replying?.let { x ->
        var text by remember { mutableStateOf("") }
        Sheet("ردّ على ${x.getString("name")}", { replying = null }) {
            Txt(x.getString("body"), 15, P.muted, lines = 4)
            Field(text, "اكتب ردّك", 700, multi = true) { text = it }
            Big("أرسل", I.Send, enabled = text.trim().length >= 3 && !s.busy) { s.runTask { request("majlis/benefit", obj("id" to c!!.id, "part" to part, "body" to text.trim(), "parent" to x.getString("id")), s.token); replying = null; go++ } }
        }
    }
    flag?.let { x ->
        val mine = x.optInt("mine") == 1
        Sheet(if (mine) "احذف ما كتبته؟" else "أبلغ عنها وأخفها؟", { flag = null }) {
            Big(if (mine) "احذف" else "أبلغ وأخفِ", enabled = !s.busy) { s.runTask { request(if (mine) "majlis/remove" else "majlis/report", obj("benefit" to x.getString("id")), s.token); flag = null; go++; if (mine) s.loadCircle() } }
            if (!mine) Big("احظر ${x.getString("name")}", kind = 1, enabled = !s.busy) { s.runTask { request("block", obj("benefit" to x.getString("id")), s.token); flag = null; go++; s.notice = "لن ترى ما يكتبه بعد الآن، ولن يرى ما تكتب" } }
            Big("تراجع", kind = 1) { flag = null }
        }
    }
}

@Composable
private fun Question(q: JSONObject, free: Boolean, pick: (Int) -> Unit) {
    val options = q.getJSONArray("options")
    val told = q.has("correct")
    var chosen by remember(q) { mutableIntStateOf(-1) }
    val choice = q.optInt("choice", -1)
    Column(fill.background(P.card, RoundedCornerShape(26.dp)).padding(18.dp), Arrangement.spacedBy(10.dp)) {
        Row(fill, Arrangement.SpaceBetween) { Txt("سؤال الورد", 13, P.amber, true); if (!told) Txt("محاولة واحدة", 12, P.muted) }
        Head(q.getString("question"), 19, tall = 1.6f)
        for (i in 0 until options.length()) {
            val right = told && i == q.getInt("correct")
            val wrong = told && i == choice && !right
            val back by animateColorAsState2(if (right) P.teal else if (wrong || !told && i == chosen) P.cream else P.bg)
            Row(fill.press(!told && free) { chosen = i }.semantics { selected = !told && chosen == i || told && choice == i }.border(1.dp, if (!told && chosen == i) P.gold else Color.Transparent, RoundedCornerShape(17.dp)).background(back, RoundedCornerShape(17.dp)).padding(horizontal = 16.dp, vertical = 13.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Txt(options.getString(i), 15, if (right) Color.White else P.ink, right, Modifier.weight(1f))
                if (!told && i == chosen) Icon(I.Check, null, Modifier.size(19.dp), P.amber) else if (right) Icon(I.Check, null, Modifier.size(19.dp), P.honey) else if (wrong) Icon(I.Close, null, Modifier.size(18.dp), P.amber)
            }
        }
        if (!told) Big("تأكيد الإجابة", I.Check, enabled = free && chosen >= 0) { pick(chosen) }
        AnimatedVisibility(told) {
            Column(Modifier.padding(top = 4.dp), Arrangement.spacedBy(6.dp)) {
                Txt(if (choice == q.optInt("correct")) "أصبت." else "الجواب كما في الكتاب:", 14, P.link, true)
                if (q.optString("quote").isNotBlank()) Txt("«${q.optString("quote")}»", 18, P.ink, font = Taha, tall = 1.85f)
            }
        }
    }
}

@Composable
private fun Benefit(x: JSONObject, reply: () -> Unit, flag: (JSONObject) -> Unit, thank: (Boolean) -> Unit) {
    val mine = x.optInt("mine") == 1
    val on = x.optInt("thanked") == 1
    Column(fill, Arrangement.spacedBy(8.dp)) {
        Row(fill, Arrangement.spacedBy(11.dp), Alignment.CenterVertically) {
            Box(Modifier.size(36.dp).background(P.teal, CircleShape), Alignment.Center) { Head(x.getString("name").trim().take(1), 16, P.honey, tall = 1.25f) }
            Txt(x.getString("name"), 15, P.ink, true, Modifier.weight(1f), 1)
            Round(if (mine) I.DeleteOutline else I.Flag, if (mine) "احذف" else "أبلغ", P.muted, Color.Transparent, 38) { flag(x) }
        }
        Txt(x.getString("body"), 16, tall = 1.75f)
        Row(Modifier, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            val count = x.optInt("thanks")
            if (mine) { if (count > 0) Txt("انتفع بها ${membersWord(count)}", 13, P.amber) } else Chip(if (count > 0) "انتفعت ${ar(count)}" else "انتفعت", on, I.Favorite) { thank(!on) }
            Chip("ردّ", false, I.Forum) { reply() }
        }
        arr(x.optJSONArray("replies")).forEach { r ->
            Row(fill.padding(start = 16.dp).background(P.card, RoundedCornerShape(16.dp)).padding(start = 14.dp, top = 7.dp, bottom = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) { Txt(r.getString("name"), 13, P.link, true, lines = 1); Txt(r.getString("body"), 15) }
                Round(if (r.optInt("mine") == 1) I.DeleteOutline else I.Flag, if (r.optInt("mine") == 1) "احذف الرد" else "أبلغ عن الرد", P.muted.copy(.7f), Color.Transparent, 36) { flag(r) }
            }
        }
        Spacer(Modifier.height(4.dp)); Hair()
    }
}

// ================================================================ في الصفحة الرئيسية وفي القارئ
@Composable
fun ClubLine() {
    val s = lib
    val n = nav
    val c = s.circle ?: return
    val due = if (c.joined) c.due(s.day) else null
    if (c.over(s.day) && !c.joined) return
    Row(fill.press { n.open("council") }.clip(RoundedCornerShape(24.dp)).dial(.10f, 46.dp, .3f, 12.dp, 30).padding(horizontal = 16.dp, vertical = 14.dp), Arrangement.spacedBy(15.dp), Alignment.CenterVertically) {
        Canvas(Modifier.size(50.dp, 81.dp)) { hourglass(glasses[0], c.together, 0f, false, 0f, .6f) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(1.dp)) {
            Txt("مجلس القراءة", 12, P.honey)
            Head(c.title, 18, Color.White, lines = 2)
            Txt(when { !c.joined -> "${membersWord(c.members)}. انضم إليهم"; c.whole -> "أتممته، ولك ${pointsWord(c.points)}"; due != null -> "${wardName(due)} ينتظرك"; !c.begun(s.day) -> "يبدأ ${dateSaid(c.days.first().day)}"; else -> "أتممت ورد اليوم" }, 13, Color.White.copy(.88f), lines = 1)
        }
        Icon(I.ChevronLeft, null, Modifier.size(19.dp), P.honey)
    }
}

/** في أسفل القارئ: ما بقي من الورد، ثم زر إتمامه. */
@Composable
fun WardPill(page: Int, mod: Modifier) {
    val s = lib
    val n = nav
    val w = s.ward ?: return
    val left = w.to - page - 1
    val ready = left <= 0 && Turned.rest == 0
    Row(mod.press(!s.busy) {
        if (ready) s.runTask { s.finishWard(w.circle, w.part); s.ward = null; n.back(); n.open("ward", arg = w.part) }
        else s.notice = "ينتهي ${wardName(w.part)} عند صفحة ${ar(w.to)}"
    }.shadow(6.dp, CircleShape, ambientColor = P.night, spotColor = P.night).background(if (ready) goldLeaf else SolidColor(P.teal), CircleShape).padding(horizontal = 14.dp, vertical = 6.dp), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
        Icon(if (ready) I.Check else I.Flag, null, Modifier.size(16.dp), if (ready) Color(0xff3A2903) else P.honey)
        Txt(if (ready) "أتممت الورد" else if (left <= 0) "بقي أقل من صفحة" else "بقي ${pagesWord(left)}", 13, if (ready) Color(0xff3A2903) else Color.White, true, tall = 1.35f)
    }
}
