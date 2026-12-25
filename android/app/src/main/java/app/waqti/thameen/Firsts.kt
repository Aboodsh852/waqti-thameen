package app.waqti.thameen

import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*

// أول دقيقة لقارئ جديد، والقراءة حين يضعف الاتصال أو ينقطع.

/** يعيد المحاولة وحده ما دام الاتصال غائبًا: بعد خمس ثوانٍ، ثم أطول فأطول حتى نصف دقيقة. */
@Composable
fun KeepTrying(on: Boolean, act: () -> Unit) {
    var turn by remember { mutableIntStateOf(0) }
    val again by rememberUpdatedState(act)
    LaunchedEffect(on, turn) {
        if (!on) { turn = 0; return@LaunchedEffect }
        delay((5000L shl turn.coerceAtMost(3)).coerceAtMost(30000L))
        turn++
        again()
    }
}

/** لا صمت في الانتظار: بعد لحظة نقول ما يجري، وإن طال قلنا لماذا. */
@Composable
fun SlowNote(what: String, color: Color, mod: Modifier = Modifier) {
    var step by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) { delay(900); step = 1; delay(7000); step = 2 }
    AnimatedVisibility(step > 0, mod, fadeIn(tween(350)), fadeOut()) { Txt(if (step < 2) what else "الاتصال بطيء، ما زلنا نحاول", 14, color, center = true) }
}

private val lostLine = message(java.io.IOException())

/** حين لا يصل النص: السبب، وما الذي سيحدث وحده، وزر لمن لا ينتظر. */
@Composable
fun Lost(problem: String, fg: Color, dim: Color, again: () -> Unit) {
    KeepTrying(problem == lostLine, again)
    Column(Modifier.widthIn(max = 330.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
        if (problem == lostLine) {
            Head("لا يصل الإنترنت الآن", 20, fg, center = true)
            Txt("يظهر النص وحده حين يعود الاتصال. وما فتحته من الصفحات قبل ذلك يُقرأ بلا إنترنت.", 15, dim, center = true, tall = 1.75f)
        } else Txt(problem, 16, fg, center = true)
        Spacer(Modifier.height(2.dp))
        Big(if (problem == lostLine) "حاول الآن" else "أعد المحاولة", I.Refresh, Modifier) { again() }
    }
}

/** أول كتاب يُفتح: كيف تُقلَب الورقة وأين الأدوات. مرة واحدة، ويخفيها أي لمس. */
@Composable
fun FirstLook(done: () -> Unit) {
    var on by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { delay(1300); on = true }
    AnimatedVisibility(on, enter = fadeIn(tween(420)), exit = fadeOut()) {
        Column(Modifier.fillMaxSize().background(P.night.copy(.97f)).pointerInput(Unit) { detectTapGestures { done() } }.systemBarsPadding().padding(bottom = 22.dp)) {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                Row(fill.weight(1f)) {
                    Edge(Modifier.weight(.25f), I.ChevronLeft, "الصفحة التالية", false)
                    Fold()
                    Column(Modifier.weight(.5f).fillMaxHeight().padding(horizontal = 14.dp), Arrangement.spacedBy(42.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                        Tip(I.MoreHoriz, "المس الوسط", "تظهر الأدوات: الخط والفهرس والبحث والسؤال")
                        Tip(I.Hand, "اضغط مطوّلًا ثم اسحب", "لتحدّد ما شئت، فتظلّله أو تنسخه أو تسأل عنه")
                    }
                    Fold()
                    Edge(Modifier.weight(.25f), I.ChevronLeft, "الصفحة السابقة", true)
                }
            }
            Txt("المس الحافة أو اسحب الورقة بإصبعك", 14, Color.White.copy(.82f), mod = fill.padding(bottom = 16.dp), center = true)
            Big("ابدأ القراءة", I.AutoStories, fill.padding(horizontal = 30.dp), 2) { done() }
        }
    }
}

@Composable
private fun Edge(mod: Modifier, icon: ImageVector, title: String, turned: Boolean) {
    val sway by rememberInfiniteTransition(label = "edge").animateFloat(0f, 1f, infiniteRepeatable(tween(1100, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "sway")
    Column(mod.fillMaxHeight(), Arrangement.spacedBy(12.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
        Box(Modifier.offset(x = ((if (turned) 1 else -1) * 5f * sway).dp).size(50.dp).border(1.3.dp, goldLeaf, CircleShape), Alignment.Center) { Icon(icon, null, Modifier.size(24.dp).rotate(if (turned) 180f else 0f), P.honey) }
        Txt(title, 14, Color.White, true, center = true, tall = 1.4f)
    }
}

@Composable
private fun Tip(icon: ImageVector, title: String, line: String) {
    Column(Modifier, Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
        Icon(icon, null, Modifier.size(30.dp), P.honey)
        Head(title, 18, Color.White, center = true)
        Txt(line, 14, Color.White.copy(.82f), center = true, tall = 1.6f)
    }
}

/** خط مخفّف يبيّن أين تنتهي حافة اللمس. */
@Composable
private fun Fold() = Canvas(Modifier.width(1.dp).fillMaxHeight().padding(vertical = 60.dp)) {
    drawLine(P.honey.copy(.5f), Offset(0f, 0f), Offset(0f, size.height), 1.2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 7.dp.toPx())))
}

/** كتاب واحد مقترح لمن لم يقرأ بعد: لمسة واحدة وهو في الصفحة الأولى. */
@Composable
fun FirstBook(b: Book, line: String) {
    val n = nav
    val shape = RoundedCornerShape(24.dp)
    val color = if (P.dark) P.card else Color(0xFFF8F5EC)
    Column(fill.clip(shape).background(Brush.linearGradient(listOf(color, P.bg, color))).border(1.dp, P.amber.copy(.15f), shape).padding(16.dp), Arrangement.spacedBy(15.dp)) {
        Row(fill.press { n.open("book", b) }, Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
            Binding(b, Modifier.width(98.dp).shadow(7.dp, RoundedCornerShape(4.dp)))
            Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
                Txt("كتاب أول نقترحه", 13, P.amber, true)
                Head(b.title.substringBefore(" - "), 21, lines = 3, tall = 1.45f)
                Txt(b.author, 13, P.muted, lines = 1)
                Txt(line, 15, P.ink, tall = 1.6f)
                if (b.length > 0) Txt("يُقرأ في نحو " + roughly(b.length * 75 / 60), 13, P.muted)
            }
        }
        Big("ابدأ القراءة", I.AutoStories) { n.read(b) }
    }
}

/** حفظ الصفحات القادمة يمضي وإن خرج القارئ من صفحة الكتاب. */
object Keeping {
    class Work(val total: Int) { var done by mutableIntStateOf(0) }
    val now = mutableStateMapOf<Int, Work>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val jobs = HashMap<Int, Job>()
    fun start(book: Int, pages: List<Int>, failed: (Exception) -> Unit) {
        if (now.containsKey(book) || pages.isEmpty()) return
        val work = Work(pages.size)
        now[book] = work
        jobs[book] = scope.launch {
            try {
                for (p in pages) {
                    if (!Shamela.has(book, p)) { try { Shamela.page(book, p) } catch (_: ServiceError) { }; delay(220) }
                    work.done++
                }
            } catch (e: CancellationException) { throw e } catch (e: Exception) { failed(e) } finally { now.remove(book); jobs.remove(book) }
        }
    }
    fun stop(book: Int) { jobs.remove(book)?.cancel(); now.remove(book) }
}

/** سطر واحد في صفحة الكتاب: كم حُفظ منه، ولمسة تحفظ ما يلي للسفر وضعف الاتصال. */
@Composable
fun KeepLine(b: Book, total: Int, mod: Modifier = fill) {
    val s = lib
    val work = Keeping.now[b.sh]
    val kept by produceState(0, work == null) { value = withContext(Dispatchers.IO) { Shamela.stored(b.sh) } }
    val from = s.int("pos-" + b.id) + 1
    val whole = kept >= total
    fun begin() = Keeping.start(b.sh, (from..minOf(total, from + 99)).toList()) { s.notice = message(it) }
    Row(mod.press(!whole) { if (work == null) begin() else Keeping.stop(b.sh) }.background(P.card, RoundedCornerShape(18.dp)).padding(start = 16.dp, end = 12.dp, top = 11.dp, bottom = 11.dp), Arrangement.spacedBy(13.dp), Alignment.CenterVertically) {
        Icon(if (whole) I.TaskAlt else I.DownloadForOffline, null, Modifier.size(22.dp), if (whole) P.gold else P.link)
        Column(Modifier.weight(1f), Arrangement.spacedBy(if (work != null) 6.dp else 0.dp)) {
            Txt("القراءة بلا إنترنت", 14, P.ink, true, tall = 1.5f)
            if (work != null) Meter(work.done.toFloat() / work.total)
            else Txt(when { whole -> "الكتاب كله محفوظ على هاتفك"; kept > 0 -> "محفوظ على هاتفك " + pagesWord(kept); else -> "احفظ ما ستقرؤه للسفر وضعف الاتصال" }, 13, P.muted, lines = 2, tall = 1.5f)
        }
        if (work != null) Txt("${ar(work.done)} من ${ar(work.total)}", 13, P.link, true)
        else if (!whole) Txt("احفظ", 14, P.link, true, Modifier.padding(horizontal = 6.dp))
    }
}

/** أين وصلنا في الجواب: أربع خطوات، ما تمّ منها وما نحن فيه. */
@Composable
fun Path4(at: Int, steps: List<Pair<String, String>>) {
    val beat by rememberInfiniteTransition(label = "beat").animateFloat(.35f, 1f, infiniteRepeatable(tween(760, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "now")
    Column(Modifier.widthIn(max = 330.dp)) {
        steps.forEachIndexed { i, (title, line) ->
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), Arrangement.spacedBy(14.dp)) {
                Column(Modifier.width(26.dp).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(Modifier.size(26.dp).then(if (i < at) Modifier.background(goldLeaf, CircleShape) else Modifier.border(1.5.dp, if (i == at) P.link else P.line, CircleShape)), Alignment.Center) {
                        if (i < at) Icon(I.Check, null, Modifier.size(15.dp), Color(0xff3A2903))
                        else if (i == at) Box(Modifier.size(11.dp).graphicsLayer { alpha = beat }.background(P.link, CircleShape))
                    }
                    if (i < steps.size - 1) Box(Modifier.width(1.5.dp).weight(1f).background(if (i < at) P.gold.copy(.6f) else P.line))
                }
                Column(Modifier.weight(1f).padding(bottom = 20.dp)) {
                    Txt(title, 16, if (i <= at) P.ink else P.muted.copy(.75f), i == at, tall = 1.55f)
                    if (line.isNotBlank() && i <= at) Txt(line, 13, P.muted, lines = 2, tall = 1.55f)
                }
            }
        }
    }
}
