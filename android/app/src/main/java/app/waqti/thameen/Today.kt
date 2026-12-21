package app.waqti.thameen

import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.layout.layout
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.platform.*
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import kotlin.math.roundToInt

class Quest(val title: String, val prize: Int, val have: Int, val need: Int, val unit: (Int) -> String)

fun quests(s: Library): List<Quest> {
    val d = s.day.toEpochDay().toInt()
    val first = Quest("أتمّ وِرد اليوم", 10, s.minutes, s.goal, ::minutesWord)
    val second = when (d % 3) {
        0 -> Quest("اقرأ عشر صفحات", 8, s.pagesOn(s.day), 10, ::pagesWord)
        1 -> Quest("جلسة واحدة من ١٥ دقيقة", 12, s.int("long-${s.day}"), 15, ::minutesWord)
        else -> Quest("اقرأ خمس صفحات", 5, s.pagesOn(s.day), 5, ::pagesWord)
    }
    val third = when (d % 2) {
        0 -> Quest("احفظ مقتطفًا أعجبك", 5, s.int("qt-${s.day}"), 1) { ar(it) }
        else -> Quest("زِد خمس دقائق على وِردك", 10, s.minutes, s.goal + 5, ::minutesWord)
    }
    return listOf(first, second, third)
}

@Composable
fun Today(focus: Focus) {
    val s = lib
    val n = nav
    val scroll = rememberScrollState()
    val far = with(LocalDensity.current) { 250.dp.roundToPx() }
    Strip { scroll.value > far }
    Column(Modifier.fillMaxSize().background(P.bg).verticalScroll(scroll)) {
        Hero(focus)
        val now = s.current
        Column(fill.padding(horizontal = 22.dp).padding(top = 18.dp), Arrangement.spacedBy(26.dp)) {
            if (now != null) WhereYouLeft(now)
            ClubLine()
            if (now == null) FirstSteps()
            Week()
            Gem()
            Quests()
        }
        if (now != null) Column(fill.padding(top = 30.dp), Arrangement.spacedBy(14.dp)) {
            Box(Modifier.padding(horizontal = 22.dp)) { Section("على رفّك", "كلها") { n.open("shelf") } }
            ShelfRow(s.recent().filter { it.readable }.drop(1).ifEmpty { s.recent() }.take(10), 84.dp, 22.dp) { if (s.done(it)) n.open("book", it) else n.read(it) }
        }
        Column(fill.padding(horizontal = 22.dp).padding(top = 24.dp), Arrangement.spacedBy(26.dp)) { Memory() }
        Spacer(Modifier.navigationBarsPadding().height(116.dp))
    }
}

/** الترويسة: ساعة وِردك. الرمل الباقي في أعلاها هو ما بقي من يومك. */
@Composable
private fun Hero(focus: Focus) {
    val s = lib
    val n = nav
    val orbit = DailyOrbit(s.goal, s.minutes, 0)
    val t by seconds(orbit.remaining > 0)
    val light by tiltLight()
    val f by animateFloatAsState(orbit.fraction, tween(950, easing = FastOutSlowInEasing), label = "sand")
    val g = myGlass()
    val sky = s.sky
    val dense = LocalDensity.current.density
    LaunchedEffect(g) { delay(1200); Art.warm(g, 420 * dense) }
    val mic = voice { n.open("answer", text = question(it).toString()) }
    val bars = WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal)
    Box(fill.clockHorizon(sky, .77f, .255f)) {
        Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(29.dp)
            .background(P.bg, RoundedCornerShape(topStart = 29.dp, topEnd = 29.dp)))
        Column(Modifier.align(Alignment.TopCenter).windowInsetsPadding(bars).widthIn(max=720.dp).fillMaxWidth()) {
            Row(fill.padding(horizontal=22.dp,vertical=10.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                Image(painterResource(R.drawable.wordmark), "وقتي ثمين", Modifier.width(86.dp))
                Row(Modifier.press { n.open("journey") }.semantics(true) {
                    contentDescription = if (s.streak > 0) "رحلتي، تتابع " + daysWord(s.streak) else "رحلتي"
                }.background(Color(0x53071A2C), CircleShape)
                    .border(1.dp, Color.White.copy(.18f), CircleShape).padding(horizontal=11.dp,vertical=8.dp),
                    Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                    Icon(if (s.streak > 0) I.LocalFireDepartment else I.Insights, null, Modifier.size(17.dp), P.honey)
                    Txt(if (s.streak == 0) "رحلتي" else if (s.streak == 1) "أول يوم" else daysWord(s.streak),
                        13, Color.White, true, lines=1)
                    Icon(I.ChevronLeft, null, Modifier.size(14.dp), Color.White.copy(.72f))
                }
            }
            BoxWithConstraints(fill.padding(start=21.dp,end=6.dp,bottom=16.dp)) {
                val small = maxWidth < 354.dp || LocalDensity.current.fontScale > 1.22f
                val diam = minOf(maxWidth * (if (small) .48f else .525f),258.dp)
                Row(fill, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), Arrangement.spacedBy(5.dp)) {
                        Row(Modifier.press { n.ask("goal") }.semantics(true) { contentDescription = "تغيير وِرد اليوم" },
                            Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
                            Txt("وِرد اليوم", 15, P.honey, true)
                            Icon(I.EditNote, null, Modifier.size(19.dp), P.honey)
                        }
                        Head(when {
                            orbit.remaining == 0 -> "اكتمل وِردك"
                            orbit.credited == 0 -> minutesSaid(s.goal)
                            else -> "بقيت " + minutesSaid(orbit.remaining)
                        }, if (small) 24 else 29, Color.White, lines=3, tall=1.37f)
                        Txt(if (orbit.credited == 0) "أضئ نجمتك الأولى" else "قرأت " + ar(orbit.credited) + " من " + minutesWord(s.goal),
                            13, Color.White.copy(.9f), lines=3)
                        Spacer(Modifier.height(4.dp))
                        Row(Modifier.press {
                            if (!focus.begun) { focus.aim(orbit.session); focus.plan(1) }
                            n.open("focus")
                        }.background(goldLeaf, CircleShape).heightIn(min=46.dp).padding(horizontal=if (small) 11.dp else 16.dp,vertical=7.dp),
                            Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                            Icon(I.PlayArrow,null,Modifier.size(17.dp), Color(0xff392607))
                            Txt(when {
                                focus.begun -> "تابع الجلسة"
                                orbit.remaining == 0 -> "زد ٥ دقائق"
                                else -> "جلسة " + ar(orbit.session) + " د"
                            }, 14, Color(0xff392607), true, lines=2, tall=1.35f)
                        }
                    }
                    Canvas(Modifier.size(diam).press { n.open("focus") }.orbitDial(sky, {f}, {f}).semantics {
                        contentDescription = "الساعة الرملية، قرأت " + minutesWord(s.minutes) + " من " + minutesWord(s.goal)
                    }) {
                        inset(0f,size.height * .116f) { hourglass(g, f, t, orbit.remaining > 0, light * .0035f, 1.1f) }
                    }
                }
            }
            Box(fill.padding(horizontal = 20.dp)) { AskBar("اسأل الكتب، أو ابحث عن كتاب", mic = mic) { n.open("ask") } }
        }
    }
}

/** الكتاب كما تركته: غلافه، وآخر سطر بلغته. */
@Composable
private fun WhereYouLeft(b: Book) {
    val s = lib
    val n = nav
    val pos = s.int("pos-" + b.id)
    val total = s.int("total-" + b.id)
    var page by remember(b.id, pos) { mutableStateOf<ShPage?>(null) }
    LaunchedEffect(b.id, pos) {
        if (b.sh > 0) page = runCatching { Shamela.page(b.sh, pos + 1) }.getOrNull()
        else if (b.txt) page = withContext(Dispatchers.IO) {
            runCatching {
                val file = s.content(b)
                if (file.length() > 350000) null else split(file.readText()).getOrNull(pos)?.let { text ->
                    ShPage(pos + 1, "", pos + 1, "", text.lines().filter { it.isNotBlank() }.map { Para(it, emptyList(), false, false) })
                }
            }.getOrNull()
        }
    }
    val anchor = s.readerSpot(b, pos, 1)
    val line = page?.paras?.getOrNull(anchor.para)?.takeUnless { it.foot || it.head }?.text?.drop(anchor.at)?.takeIf { it.isNotBlank() }
    val text = line ?: page?.paras?.firstOrNull { !it.foot && !it.head && it.text.length > 40 }?.text ?: page?.paras?.firstOrNull { !it.foot }?.text
    val color = if (P.dark) P.card else Color(0xFFF8F5EC)
    Column(fill.clip(round).background(Brush.linearGradient(listOf(color, P.bg, color))).border(1.dp, P.amber.copy(.15f), round).padding(16.dp), Arrangement.spacedBy(14.dp)) {
        Row(fill.press { n.read(b) }, Arrangement.spacedBy(16.dp)) {
            Binding(b, Modifier.width(90.dp).shadow(7.dp, RoundedCornerShape(4.dp)).press { n.open("book", b) }.semantics { contentDescription = "عن الكتاب" })
            Column(Modifier.weight(1f).padding(top = 2.dp)) {
                Txt("حيث توقّفت", 13, P.amber, true)
                Head(b.title, 20, lines = 2, tall = 1.45f)
                if (b.author.isNotBlank()) Txt(b.author, 13, P.muted, lines = 1)
                if (!text.isNullOrBlank()) Box(Modifier.padding(top = 5.dp)) {
                    Txt(text, 17, P.ink, lines = 2, font = Taha, tall = 1.8f)
                }
            }
        }
        val target = s.target(b)
        val left = if (target != null) (target - pos).coerceAtLeast(0) else 0
        Row(fill, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {

            if (target != null) { val from = s.opened(b); Box(Modifier.weight(1f)) { Meter(if (target == from) 1f else (pos - from).toFloat() / (target - from)) }; Txt(if (left == 0) "تمّ نصيب اليوم" else "بقي ${pagesWord(left)}", 13, P.muted) }
            else { Box(Modifier.weight(1f)) { Meter(s.progress(b)) }; if (total > 0) Txt("${ar(pos + 1)} من ${ar(total)}", 13, P.muted) }
        }
        Row(fill, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Big("أكمل", I.AutoStories, Modifier.weight(1f)) { n.read(b) }
            Big("دفتر الكتاب", I.EditNote, Modifier.weight(1.12f), 1) { n.open("notebook", b) }
        }
    }
}

@Composable
private fun FirstSteps() {
    val n = nav
    val s = lib
    Column(fill, Arrangement.spacedBy(14.dp)) {
        Head("من أين تبدأ؟", 21)
        Txt("كتب قصيرة تُختم في أيام. افتح أيها شئت، ويبدأ الوقت وحده.", 15, P.muted)
        if (s.ready) Box(Modifier.layoutWide()) { ShelfRow(paths.take(2).flatMap { it.books }.distinct().mapNotNull { Shamela.book(it) }, 96.dp, 22.dp) { n.open("book", it) } }
        paths.take(3).forEach { PathLine(it) }
    }
}

/** يمدّ الصف إلى حافتي الشاشة خارج هامش الصفحة. */
fun Modifier.layoutWide(side: Dp = 22.dp) = layout { m, c -> val p = m.measure(c.copy(maxWidth = c.maxWidth + (side * 2).roundToPx(), minWidth = c.maxWidth + (side * 2).roundToPx())); layout(c.maxWidth, p.height) { p.place(-side.roundToPx(), 0) } }

@Composable
fun PathLine(p: Trail) {
    val n = nav
    val s = lib
    val list = if (s.ready) p.books.mapNotNull { Shamela.book(it) } else emptyList()
    val done = list.count { s.done(it) }
    Column(fill.press { n.open("path", arg = paths.indexOf(p)) }) {
        Row(fill.padding(vertical = 11.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Box(Modifier.size(58.dp, 52.dp)) { list.take(3).reversed().forEachIndexed { i, b -> Binding(b, Modifier.align(Alignment.CenterStart).offset(x = (10 * (minOf(3, list.size) - 1 - i)).dp).width(32.dp)) } }
            Column(Modifier.weight(1f)) { Head(p.title, 16); Txt(p.line, 13, P.muted, lines = 1) }
            Txt(if (done > 0) "${ar(done)} من ${ar(p.books.size)}" else booksWord(p.books.size), 13, P.muted)
            Icon(I.ChevronLeft, null, Modifier.size(17.dp), tint = P.muted.copy(.6f))
        }
        Hair()
    }
}

private val dayNames = listOf("الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت", "الأحد")

/** سبعة أيام، لكل يوم ساعته. */
@Composable
fun Week() = StarWeek()

@Composable
fun DayGlass(v: Float, mod: Modifier = Modifier.size(32.dp, 44.dp)) {
    val line = if (v >= 1f) Color(0xffB88A30) else if (v > 0f) P.link else if (P.dark) P.line else Color(0xffC6D6D5)
    val back = if (v >= 1f) P.cream else if (v > 0f) P.soft.copy(.6f) else P.card
    val dry = P.soft
    Canvas(mod) { miniGlass(v, line, if (v > 0f) Brush.linearGradient(listOf(Color(0xffF0D182), Color(0xffD2A443), Color(0xffB07F27)), Offset.Zero, Offset(size.width, size.height)) else SolidColor(dry), back) }
}

/** فائدة اليوم: نص حرفي من كتاب، وموضعه. */
@Composable
private fun Gem() {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    var shift by remember { mutableIntStateOf(0) }
    val all by produceState<List<List<String>>>(emptyList()) { value = withContext(Dispatchers.IO) { runCatching { ctx.assets.open("gems.tsv").bufferedReader().readLines().map { it.split('\t') }.filter { it.size > 3 } }.getOrDefault(emptyList()) } }
    if (all.isEmpty() || !s.ready) return
    val g = all[((s.day.toEpochDay() * 7 + shift) % all.size).toInt()]
    val b = Shamela.book(g[0].toInt()) ?: return
    Column(fill.background(P.cream, RoundedCornerShape(24.dp)).padding(horizontal = 20.dp, vertical = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
        Txt("فائدة اليوم", 12, P.amber)
        Txt(g[3], 20, P.ink, font = Taha, tall = 1.85f, center = true)
        Row(fill, verticalAlignment = Alignment.CenterVertically) {
            Txt(listOf(b.title.substringBefore(" - "), b.author, ar(g[2])).filter { it.isNotBlank() }.joinToString("، "), 12, P.amber, mod = Modifier.weight(1f).press { n.read(b, g[1].toInt() - 1, g[3]) }, lines = 2)
            Round(I.Share, "شارك الفائدة", P.amber, Color.Transparent, 38) { shareCard(ctx, g[3], b.title.substringBefore(" - "), listOf(b.author, ar(g[2])).filter { it.isNotBlank() }.joinToString("، ")) }
            Round(I.Refresh, "فائدة أخرى", P.amber, Color.Transparent, 38) { shift++ }
        }
    }
}

@Composable
fun Quests() {
    val s = lib
    Column(fill) {
        Head("مهام اليوم", 19, mod = Modifier.padding(bottom = 4.dp))
        quests(s).forEachIndexed { i, q ->
            val done = q.have >= q.need
            val taken = s.flag("quest-${s.day}-$i")
            Row(fill.heightIn(min = 60.dp).padding(vertical = 6.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                val v by animateFloatAsState((q.have.toFloat() / q.need).coerceIn(0f, 1f), tween(900), label = "q")
                DayGlass(v, Modifier.size(25.dp, 34.dp))
                Column(Modifier.weight(1f)) {
                    Txt(q.title, 15, P.ink)
                    Txt(if (taken) "أُضيفت ${grainsWord(q.prize)}" else if (done) "تمّت" else if (q.have == 0) "لم تبدأ بعد" else "${ar(q.have)} من ${q.unit(q.need)}", 12, P.muted)
                }
                if (done && !taken) Box(Modifier.press { s.claim(i, q.prize); s.notice = "أُضيفت ${grainsWord(q.prize)} إلى ساعتك" }.background(goldLeaf, CircleShape).padding(horizontal = 15.dp, vertical = 8.dp)) { Txt("خذ ${grainsWord(q.prize)}", 13, Color(0xff3A2903), true) }
                else if (taken) Icon(I.Check, null, Modifier.size(20.dp), P.gold) else Txt("+${ar(q.prize)}", 14, P.amber)
            }
            if (i < 2) Hair()
        }
    }
}

/** مقتطف قديم يعود إليك، واحد في اليوم. */
@Composable
private fun Memory() {
    val s = lib
    val n = nav
    if (s.quotes.isEmpty()) return
    val q = s.quotes[(s.day.toEpochDay() * 7 % s.quotes.size).toInt()]
    Column(fill, Arrangement.spacedBy(10.dp)) {
        Section("من مقتطفاتك", "كلها") { n.open("quotes") }
        QuoteTile(q)
        val due = s.due().size
        if (due > 0) Big("راجع ${ar(due)} من مقتطفاتك", I.Cards, kind = 1) { n.open("review") }
    }
}

private val months = listOf("كانون الثاني", "شباط", "آذار", "نيسان", "أيار", "حزيران", "تموز", "آب", "أيلول", "تشرين الأول", "تشرين الثاني", "كانون الأول")
fun monthName(p: String) = p.split('-').let { v -> v.getOrNull(1)?.toIntOrNull()?.let { months.getOrNull(it - 1) }?.let { "$it ${ar(v[0])}" } ?: ar(p) }

@Composable
fun GoalSheet() {
    val s = lib
    val n = nav
    var goal by remember { mutableIntStateOf(s.goal) }
    Sheet("وِردك اليومي", { n.sheet = null }) {
        Row(fill, Arrangement.spacedBy(22.dp), Alignment.CenterVertically) {
            Cased(122, 176) { HourglassView(myGlass(), 1f - goal / 130f, Modifier.size(96.dp, 155.dp), false) }
            Column(Modifier.weight(1f)) { Head(minutesSaid(goal), 28, P.link); Txt("نحو ${ar((goal * 365 / 60))} ساعة في السنة", 14, P.muted) }
        }
        Slide(goal.toFloat(), 5f..120f) { goal = (it / 5).roundToInt() * 5 }
        Big("اعتمد الوِرد") { s.set("goal", goal); n.sheet = null }
    }
}

/** منزلق رفيع: خط، وحبّة ذهب تُسحب. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Slide(value: Float, range: ClosedFloatingPointRange<Float>, night: Boolean = false, done: (() -> Unit)? = null, change: (Float) -> Unit) {
    val track = if (night) Color.White.copy(.22f) else P.soft
    val lead = if (night) Brush.horizontalGradient(listOf(P.honey, P.gold)) else SolidColor(P.link)
    Slider(
        value, change, fill.height(44.dp), valueRange = range, onValueChangeFinished = done,
        thumb = { Box(Modifier.size(24.dp).shadow(5.dp, CircleShape, ambientColor = P.night, spotColor = P.night).background(goldLeaf, CircleShape).border(2.5.dp, Color.White, CircleShape)) },
        track = { st ->
            Canvas(fill.height(5.dp)) {
                val r = CornerRadius(size.height / 2)
                drawRoundRect(track, cornerRadius = r)
                val w = size.width * ((st.value - range.start) / (range.endInclusive - range.start)).coerceIn(0f, 1f)
                drawRoundRect(lead, Offset(if (layoutDirection == LayoutDirection.Rtl) size.width - w else 0f, 0f), Size(w, size.height), r)
            }
        }
    )
}

/** أول فتح للتطبيق: قرار واحد، والساعة تتبع اختيارك. */
@Composable
fun Welcome(done: () -> Unit) {
    val s = lib
    var goal by rememberSaveable { mutableIntStateOf(20) }
    val t by seconds(true)
    val glass = myGlass()
    val f by animateFloatAsState(goal / 120f, spring(dampingRatio = 1f, stiffness = 78f), label = "goal")
    BoxWithConstraints(Modifier.fillMaxSize().clockHorizon(s.sky, .69f, if (LocalConfiguration.current.screenWidthDp > LocalConfiguration.current.screenHeightDp) .72f else .5f)) {
        val bars = WindowInsets.safeDrawing.asPaddingValues()
        val usable = (maxHeight - bars.calculateTopPadding() - bars.calculateBottomPadding()).coerceAtLeast(0.dp)
        val wide = maxWidth > usable && maxWidth >= 565.dp && LocalDensity.current.fontScale <= 1.3f
        val compact = usable < 670.dp
        val high = if (wide) minOf(maxWidth * .43f, 316.dp, (usable-84.dp).coerceAtLeast(148.dp))
            else minOf(maxWidth-48.dp, 404.dp, (usable - if (compact) 331.dp else 372.dp).coerceAtLeast(138.dp))
        val intro: @Composable () -> Unit = {
            Image(painterResource(R.drawable.wordmark), "وقتي ثمين", Modifier.width(if (compact) 108.dp else 140.dp))
            Spacer(Modifier.height(if (compact) 5.dp else 14.dp))
            Canvas(Modifier.size(high).orbitDial(s.sky,{ f },{ 0f })) {
                inset(0f, size.height*.117f) { hourglass(glass, f, t, true, glow = 1.1f) }
            }
        }
        val controls: @Composable () -> Unit = {
            Txt("كم من الوقت تريد أن تقرأ كل يوم؟", 16, Color.White, center = true)
            Head(minutesSaid(goal), 32, P.honey, center = true, tall = 1.4f)
            Slide(goal.toFloat(), 5f..120f, night = true) { goal = (it / 5).roundToInt() * 5 }
            Row(fill, Arrangement.SpaceBetween) {
                Txt("٥ دقائق", 13, Color.White.copy(.8f))
                Txt("ساعتان", 13, Color.White.copy(.8f))
            }
            Spacer(Modifier.height(if (compact) 7.dp else 18.dp))
            Big("ابدأ", kind = 2) { s.set("goal", goal); s.set("hello", true); done() }
            Txt("يمكنك تغيير هدفك في أي وقت", 13, Color.White.copy(.78f), mod = Modifier.padding(vertical = 8.dp))
        }
        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing).verticalScroll(rememberScrollState())
            .heightIn(min=usable).padding(horizontal=22.dp,vertical=9.dp),
            verticalArrangement=Arrangement.Center,horizontalAlignment=Alignment.CenterHorizontally) {
            if (wide) Row(Modifier.widthIn(max=960.dp).fillMaxWidth(),Arrangement.spacedBy(18.dp),Alignment.CenterVertically) {
                Column(Modifier.weight(1f),horizontalAlignment=Alignment.CenterHorizontally) { intro() }
                Column(Modifier.weight(1f),horizontalAlignment=Alignment.CenterHorizontally) { controls() }
            } else Column(Modifier.widthIn(max=490.dp),horizontalAlignment=Alignment.CenterHorizontally) {
                intro()
                Spacer(Modifier.height(if (compact) 10.dp else 25.dp))
                controls()
            }
        }
    }
}
