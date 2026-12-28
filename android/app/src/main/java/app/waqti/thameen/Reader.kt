package app.waqti.thameen

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.graphics.Bitmap
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.pager.*
import androidx.compose.foundation.shape.*
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.*
import androidx.compose.ui.layout.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import androidx.core.view.*
import androidx.lifecycle.*
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import java.io.File
import kotlin.math.roundToInt

class Paper(val name: String, val bg: Color, val fg: Color, val dim: Color, val lead: Color, val quote: Color, val said: Color, val dark: Boolean)

val papers = listOf(
    Paper("أبيض", Color(0xffFFFFFF), Color(0xff14262A), Color(0xff6C7F82), Color(0xff0B6A86), Color(0xff146B3A), Color(0xff8A2B22), false),
    Paper("ورق", Color(0xffFAF1DC), Color(0xff33271A), Color(0xff846F52), Color(0xff1B6070), Color(0xff3D6420), Color(0xff8C3420), false),
    Paper("سحاب", Color(0xffE4EBEA), Color(0xff1B2F33), Color(0xff5F7679), Color(0xff0E6077), Color(0xff1D6442), Color(0xff823028), false),
    Paper("ليل", Color(0xff0A2126), Color(0xffD9E5E1), Color(0xff8AA5A6), Color(0xff7CCBD8), Color(0xff9AD3A6), Color(0xffEBB09F), true),
    Paper("عتمة", Color(0xff000000), Color(0xffB6C0BD), Color(0xff75837F), Color(0xff68AEBB), Color(0xff83B78E), Color(0xffCB9687), true)
)

object Keys { var turn: ((Int) -> Unit)? = null; var leaf: ((Int) -> Unit)? = null }

internal tailrec fun android.content.Context.activity(): Activity? = when (this) { is Activity -> this; is android.content.ContextWrapper -> baseContext.activity(); else -> null }

private val ayah = Regex("﴿[^﴾]*﴾")
private val rare = Regex("[\\uFD40-\\uFD4F\\uFDFE\\uFDFF]+")
fun styled(p: Para, paper: Paper) = buildAnnotatedString {
    append(p.text)
    p.spans.forEach { s ->
        val style = when (s.kind) {
            "c1" -> SpanStyle(color = paper.said)
            "c2" -> SpanStyle(color = paper.quote)
            "c3" -> SpanStyle(color = paper.quote)
            "c4", "title" -> SpanStyle(color = paper.lead, fontWeight = FontWeight.Bold)
            "c5" -> SpanStyle(color = paper.lead, fontWeight = FontWeight.Bold)
            else -> if (s.kind.startsWith("n")) SpanStyle(color = lerp(paper.fg, paper.lead, .75f)) else null
        }
        if (style != null) addStyle(style, s.from, s.to)
    }
    ayah.findAll(p.text).forEach { addStyle(SpanStyle(color = paper.quote, fontWeight = FontWeight.Bold), it.range.first, it.range.last + 1) }
    // محارف الترضّي والترحّم موجودة في خط النسخ وحده
    rare.findAll(p.text).forEach { addStyle(SpanStyle(fontFamily = Naskh), it.range.first, it.range.last + 1) }
}

/** خطوط القراءة: عثمان طه، ونسخ، وشهرزاد، وبلكس. */
fun faceOf(i: Int) = when (i) { 1 -> Naskh; 2 -> Scheherazade; 3 -> Plex; else -> Taha }

/** موضع ضُغط عليه: الصفحة وفقرتها والحرف. */
class Held(val page: ShPage, val para: Int, val at: Int, val index: Int, val pick: Pick? = null)

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun Reader(b: Book, start: Int, find: String = "") {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    val owner = LocalLifecycleOwner.current
    val paper = papers[s.int("paper", 1).coerceIn(0, 4)]
    var card by remember { mutableStateOf<ShCard?>(null) }
    var texts by remember { mutableStateOf<List<String>>(emptyList()) }
    var pdf by remember { mutableStateOf<File?>(null) }
    var count by remember { mutableIntStateOf(if (b.sh > 0) s.int("total-" + b.id) else 0) }
    var error by remember { mutableStateOf("") }
    var tries by remember { mutableIntStateOf(0) }
    LaunchedEffect(tries) {
        try {
            if (b.sh > 0) { card = Shamela.card(b.sh); count = card!!.pages }
            else withContext(Dispatchers.IO) {
                val f = s.content(b)
                if (b.pdf) { val c = PdfRenderer(ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY)).use { it.pageCount }; pdf = f; count = c }
                else { val t = split(f.readText()); texts = t; count = t.size }
            }
            if (count < 1) throw ServiceError("file")
            error = ""
        } catch (e: CancellationException) { throw e } catch (e: Exception) { if (count < 1) error = if (b.local) "تعذّر فتح الملف. اختر PDF غير محمي أو نصًّا بترميز UTF-8." else message(e) }
    }
    if (count < 1) {
        Column(Modifier.fillMaxSize().background(paper.bg).systemBarsPadding().padding(28.dp), Arrangement.spacedBy(20.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
            Binding(b, Modifier.width(140.dp))
            Head(b.title, 20, paper.fg, center = true)
            if (error.isEmpty()) Wait("نفتح الكتاب") else { Lost(error, paper.fg, paper.dim) { tries++ }; Big("رجوع", kind = 1, mod = Modifier) { n.back() } }
        }
        return
    }

    var arrived by rememberSaveable { mutableStateOf(false) }
    val first = remember { (if (start >= 0 && !arrived) start else s.int("pos-" + b.id)).coerceIn(0, count - 1) }
    LaunchedEffect(Unit) { arrived = true }
    val mode = if (b.pdf) s.int("pdfmode", 0).coerceIn(0, 1) else s.int("mode", 0)
    val flow = mode == 2
    val leafy = mode == 0
    var leafPage by remember { mutableIntStateOf(first) }
    var spot by remember { mutableStateOf(if (start < 0 || arrived) s.readerSpot(b, first, s.int("vowels", 1)) else Spot(first, 0, 0)) }
    var trail by remember { mutableStateOf<SearchTrail?>(null) }
    var searchTarget by remember { mutableStateOf<Spot?>(null) }
    var leap by remember { mutableIntStateOf(-1) }
    var wayBack by remember { mutableIntStateOf(-1) }
    val pager = rememberPagerState(first) { count }
    val list = rememberLazyListState(first)
    val page by remember(mode) {
        derivedStateOf {
            if (leafy) leafPage else if (!flow) pager.currentPage else list.layoutInfo.let { l -> l.visibleItemsInfo.lastOrNull { it.offset <= l.viewportEndOffset * .4f }?.index ?: list.firstVisibleItemIndex }
        }
    }
    var chrome by remember { mutableStateOf(false) }
    // يُحسم عند فتح الكتاب: الصفحة الأولى قد تُحسب مقروءة والقارئ ما زال ينظر في الشرح
    val newcomer = rememberSaveable { s.int("met") == 0 && s.allPages == 0 }
    var panel by remember { mutableStateOf("") }
    var touched by remember { mutableStateOf<Held?>(null) }
    val picking = remember { Picking() }
    val board = remember { Board() }
    var footnote by remember { mutableStateOf<String?>(null) }
    var narrator by remember { mutableIntStateOf(0) }
    /** نص جئت إليه من جواب أو مقتطف: يُظلَّل في موضعه. */
    var mark by rememberSaveable { mutableStateOf(find) }
    var asking by remember { mutableStateOf<Pair<String, String>?>(null) }
    var auto by remember { mutableStateOf(false) }
    var lastTouch by remember { mutableLongStateOf(SystemClock.elapsedRealtime()) }
    val marks = s.int("vowels", 1) == 1
    var info by remember { mutableStateOf<ShPage?>(null) }
    fun jump(p: Int, back: Boolean = true, highlight: String = "", target: Spot? = null, keepResults: Boolean = false) {
        if (!keepResults) trail = null
        val t = p.coerceIn(0, count - 1)
        mark = highlight
        searchTarget = target ?: if (highlight.isBlank()) null else Spot(t, -1, 0)
        wayBack = if (back && kotlin.math.abs(t - page) > 2) page else -1
        if (leafy) leap = t + (leap / 1_000_000 + 1) * 1_000_000 else scope.launch { if (flow) list.scrollToItem(t) else pager.scrollToPage(t) }
        panel = ""
    }
    fun selectResult(t: SearchTrail) {
        val hit = t.stops[t.selected]
        trail = t; chrome = false; auto = false
        jump(hit.spot.page, false, hit.text, hit.spot, true)
    }
    /** اللمس على علامة حاشية أو اسم راوٍ يفتح خبره. */
    fun pick(p: ShPage, para: Int, at: Int): Boolean {
        footnoteAt(p, para, at)?.let { footnote = it; return true }
        narratorAt(p, para, at)?.let { narrator = it; return true }
        // اللمس على المظلَّل يحدّده كله، ليُغيَّر لونه أو يُنسخ أو يُزال
        val i = p.id - 1
        if (!chrome) s.quotesAt(b, i, para).firstOrNull { rangeOf(it, p.paras[para].text)?.contains(at) == true }?.let { q ->
            val ends = s.inked.filter { it.optString("i") == q.optString("i") && it.optInt("p") == i }.mapNotNull { h -> p.paras.getOrNull(h.optInt("q"))?.let { t -> rangeOf(h, t.text)?.let { r -> Spot(i, h.optInt("q"), r.first) to Spot(i, h.optInt("q"), r.last + 1) } } }
            if (ends.isNotEmpty()) { picking.now = Pick(mapOf(i to p), ends.minOf { it.first }, ends.maxOf { it.second }); picking.touched = true; return true }
        }
        return false
    }
    fun local(i: Int) = ShPage(i + 1, "", i + 1, "", texts.getOrNull(i).orEmpty().split('\n').filter { it.isNotBlank() }.map { Para(it, emptyList(), false, false) })
    fun turn(by: Int) { scope.launch {
        if (flow) list.animateScrollBy(by * list.layoutInfo.viewportSize.height * .86f, tween(420))
        else pager.animateScrollToPage((pager.currentPage + by).coerceIn(0, count - 1), animationSpec = tween(380, easing = FastOutSlowInEasing))
    } }
    LaunchedEffect(marks, mode, b.id) { picking.clear() }
    LaunchedEffect(picking.now != null) { if (picking.now != null) { chrome = false; auto = false } }
    // تبديل طريقة التقليب يحفظ الموضع
    var wasMode by remember { mutableIntStateOf(mode) }
    var lastPage by remember { mutableIntStateOf(first) }
    LaunchedEffect(mode) { if (mode != wasMode) { wasMode = mode; val t = lastPage; if (leafy) leafPage = t; if (flow) list.scrollToItem(t) else if (!leafy) pager.scrollToPage(t) } }

    // ---------------- الجلسة: تُحسب الثواني ما دمت تقرأ، وتتوقف وحدها إن ابتعدت
    DisposableEffect(b.id) {
        s.sit(b)
        if (s.ward?.book != b.id) s.ward = null
        onDispose { s.rise(b) }
    }
    DisposableEffect(mode, asking != null, panel) {
        val turnPage: (Int) -> Unit = { lastTouch = SystemClock.elapsedRealtime(); Keys.leaf?.invoke(it) ?: turn(it) }
        Keys.turn = turnPage.takeIf { asking == null && panel.isEmpty() }
        onDispose { if (Keys.turn === turnPage) Keys.turn = null }
    }
    val reading = n.top?.key == LocalHere.current && n.sheet == null && panel.isEmpty() &&
        touched == null && asking == null && footnote == null && narrator == 0 && (b.sh <= 0 || info != null)
    LaunchedEffect(auto, reading) {
        if (!reading) return@LaunchedEffect
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            lastTouch = SystemClock.elapsedRealtime(); s.hush()
            try { while (true) {
                delay(1000)
                val away = !auto && SystemClock.elapsedRealtime() - lastTouch > 180_000
                s.sitting.asleep = away
                if (away) s.hush() else s.beat()
            } } finally { s.hush() }
        }
    }
    LaunchedEffect(page, marks, count) {
        lastPage = page
        info = null
        val current = page
        try {
            info = when {
                b.sh > 0 -> Shamela.page(b.sh, current + 1, marks)
                !b.pdf -> local(current)
                else -> null
            }
        } catch (e: CancellationException) { throw e } catch (_: Exception) { return@LaunchedEffect }
        if (!leafy || b.pdf) s.position(b, current, count)
        // PaperBook already prepares its neighbours. Never keep prefetch jobs alive through a jump.
        if (b.sh > 0 && !leafy && current + 1 < count) launch {
            delay(400)
            try { Shamela.page(b.sh, current + 2, marks) }
            catch (e: CancellationException) { throw e } catch (_: Exception) { }
        }
        val words = info?.words ?: texts.getOrNull(page)?.count { it == ' ' } ?: 0
        // Count foreground reading seconds, excluding dialogs and time spent outside the app.
        val started = s.sitting.seconds
        val dwell = ((words * 110L).coerceIn(3500, 22000) + 999) / 1000
        snapshotFlow { s.sitting.seconds }.first { it - started >= dwell }
        s.turned(b, current, words)
    }
    // ما بعد هذه الصفحة يُحفظ بهدوء، فلا ينقطع القارئ إن ضعف الاتصال
    LaunchedEffect(page, count) {
        if (b.sh <= 0) return@LaunchedEffect
        delay(1600)
        for (p in page + 2..minOf(count, page + 9)) {
            if (withContext(Dispatchers.IO) { Shamela.has(b.sh, p) }) continue
            try { Shamela.page(b.sh, p, marks) } catch (e: CancellationException) { throw e } catch (_: ServiceError) { } catch (_: Exception) { break }
            delay(260)
        }
    }
    var cheer by remember { mutableStateOf(false) }
    val reached = s.minutes >= s.goal
    var before by remember { mutableStateOf(reached) }
    LaunchedEffect(reached) { if (reached && !before) { before = true; cheer = true; view.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS); delay(5000); cheer = false } }

    // ---------------- الشاشة: أشرطة النظام والإضاءة وإبقاؤها مضاءة
    val window = ctx.activity()?.window
    DisposableEffect(Unit) {
        onDispose { window?.let { w -> WindowCompat.getInsetsController(w, view).show(WindowInsetsCompat.Type.systemBars()); w.attributes = w.attributes.apply { screenBrightness = -1f } }; view.keepScreenOn = false }
    }
    LaunchedEffect(chrome, panel, paper) {
        window?.let { w ->
            val c = WindowCompat.getInsetsController(w, view)
            c.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            c.isAppearanceLightStatusBars = !paper.dark && !chrome; c.isAppearanceLightNavigationBars = !paper.dark
            if (chrome || panel != "") c.show(WindowInsetsCompat.Type.systemBars()) else c.hide(WindowInsetsCompat.Type.systemBars())
        }
    }
    LaunchedEffect(s.sitting.asleep, reading) { view.keepScreenOn = reading && !s.sitting.asleep }
    val light = s.int("light", -1)
    LaunchedEffect(light) { window?.let { w -> w.attributes = w.attributes.apply { screenBrightness = if (light < 0) -1f else (light / 100f).coerceAtLeast(.01f) } } }
    LaunchedEffect(auto, flow, chrome, panel, asking, touched, footnote, narrator, n.sheet) {
        if (auto && !flow) auto = false
        if (auto && flow && !chrome && panel.isEmpty() && asking == null && touched == null && footnote == null && narrator == 0 && n.sheet == null)
            owner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) { while (isActive && auto) {
            try {
                var last = withFrameNanos { it }
                while (true) { val now = withFrameNanos { it }; val px = with(view.resources.displayMetrics) { density } * (6 + s.int("rate", 4) * 5); list.scrollBy((now - last) / 1e9f * px); last = now; if (!list.canScrollForward) { auto = false; break } }
            } catch (e: CancellationException) { currentCoroutineContext().ensureActive(); delay(900) }
        } }
    }

    val face = faceOf(s.int("type"))
    val size = s.int("size", 21).coerceIn(15, 40) + if (s.int("type") == 2) 3 else 0
    val tall = s.int("tall", 20).coerceIn(15, 26) / 10f
    val side = s.int("side", 24).coerceIn(12, 44)
    val even = s.int("even", 1) == 1
    fun tapped(x: Float, width: Int) { // يسار الصفحة للتالية، ويمينها للسابقة
        if (picking.now != null) picking.clear()
        else if (chrome || flow) chrome = !chrome
        else if (x < width * .20f) turn(1) else if (x > width * .80f) turn(-1) else chrome = true
    }
    val top = WindowInsets.systemBarsIgnoringVisibilityPadding()

    Box(Modifier.fillMaxSize().background(paper.bg).pointerInput(Unit) {
        awaitPointerEventScope { while (true) { awaitPointerEvent(PointerEventPass.Initial); lastTouch = SystemClock.elapsedRealtime(); if (s.sitting.asleep) s.sitting.asleep = false } }
    }) {
        Box(Modifier.fillMaxSize().padding(bottom = if (trail != null) 56.dp else 0.dp)) {
        if (leafy && b.pdf) pdf?.let { f ->
            PdfBook(b, f, count, leafPage, leap, paper, top, { leafPage = it }, { lastTouch = SystemClock.elapsedRealtime() }, { chrome = true }, { if (chrome) { chrome = false; true } else false }, { panel = "end" }) { s.set("pdfmode", 1); s.notice = "كبّر بإصبعين. ولتقليب الورق ارجع إليه من «المظهر»" }
        }
        else if (leafy) PaperBook(
            b, count, spot.takeIf { it.page == leafPage } ?: Spot(leafPage, 0, 0), leap, paper, face, size, tall, side, even, s.int("frame", 1) == 1, marks, top,
            { i -> if (b.sh > 0) Shamela.page(b.sh, i + 1, marks) else local(i) }, {
                leafPage = it.page
                spot = it
                s.position(b, it.page, count, it, if (marks) 1 else 0)
            }, { lastTouch = SystemClock.elapsedRealtime() }, { chrome = true },
            picking, { p, k, at -> pick(p, k, at) }, { if (chrome) { chrome = false; true } else false }, { panel = "end" }, mark, searchTarget
        )
        else Column(Modifier.fillMaxSize().padding(top)) {
            Row(fill.padding(horizontal = side.dp, vertical = 7.dp), Arrangement.spacedBy(12.dp)) {
                Txt(info?.title?.ifBlank { null } ?: b.title, 13, paper.dim, lines = 1, mod = Modifier.weight(1f), tall = 1.4f)
                Txt(info?.place ?: "", 13, paper.dim, lines = 1, tall = 1.4f)
            }
            Box(Modifier.weight(1f).grips(picking, board) { if (picking.dismiss()) chrome = true }) {
                val body: @Composable (Int, Modifier) -> Unit = { i, m ->
                    if (b.sh > 0) ShamelaPage(b, i, marks, paper, face, size, tall, side, even, m, mark, picking, board, { t -> touched = t }, { p, k, at -> pick(p, k, at) }, { x, w -> tapped(x, w) })
                    else Column(m.padding(horizontal = side.dp, vertical = 10.dp)) {
                        val p = remember(i) { local(i) }
                        p.paras.forEachIndexed { k, para -> Paragraph(para, paper, face, size, tall, even, s.quotesAt(b, i, k), p, i, k, picking, board, { at -> touched = Held(p, k, at, i) }, { at -> pick(p, k, at) }, mark, { x, w -> tapped(x, w) }) }
                    }
                }
                if (b.pdf) HorizontalPager(pager, Modifier.fillMaxSize(), key = { it }) { i -> pdf?.let { PdfPage(it, i, paper.dark) { x, w -> tapped(x, w) } } }
                else if (flow) LazyColumn(Modifier.fillMaxSize(), list, contentPadding = PaddingValues(bottom = 60.dp)) {
                    items(count, key = { it }) { i ->
                        body(i, fill)
                        Row(fill.padding(horizontal = side.dp, vertical = 14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                            HorizontalDivider(Modifier.weight(1f), color = paper.dim.copy(.25f)); Txt(ar(i + 1), 12, paper.dim); HorizontalDivider(Modifier.weight(1f), color = paper.dim.copy(.25f))
                        }
                        if (i == count - 1) Finish(b, side)
                    }
                } else HorizontalPager(pager, Modifier.fillMaxSize(), beyondViewportPageCount = 1, key = { it }) { i ->
                    val scroll = rememberScrollState()
                    Column(Modifier.fillMaxSize().graphicsLayer {
                        // الصفحة التالية تنزلق من تحت الحالية
                        val o = (pager.currentPage - i) + pager.currentPageOffsetFraction
                        alpha = 1f - (kotlin.math.abs(o) * .45f).coerceIn(0f, .45f)
                    }.pointerInput(chrome) { detectTapGestures { tapped(it.x, this.size.width) } }.verticalScroll(scroll)) {
                        body(i, fill)
                        if (i == count - 1) Finish(b, side)
                        Spacer(Modifier.height(30.dp))
                    }
                }
            }
            // سطر القدم: ما يهم القارئ دون أن يقاطعه
            val chapter = card?.toc?.filter { it.page <= page + 1 }?.maxByOrNull { it.page }
            val next = card?.toc?.filter { it.page > page + 1 }?.minOfOrNull { it.page } ?: (count + 1)
            val pace = s.pace(b)
            Column(fill.padding(horizontal = side.dp).padding(top = 4.dp, bottom = 8.dp), Arrangement.spacedBy(5.dp)) {
                val part by animateFloatAsState((page + 1f) / count, tween(400), label = "part")
                Canvas(fill.height(2.5.dp)) {
                    drawRoundRect(paper.dim.copy(.22f), cornerRadius = androidx.compose.ui.geometry.CornerRadius(4f))
                    val w = this.size.width * part
                    drawRoundRect(P.gold, Offset(this.size.width - w, 0f), androidx.compose.ui.geometry.Size(w, this.size.height), androidx.compose.ui.geometry.CornerRadius(4f))
                }
                Row(fill, Arrangement.SpaceBetween) {
                    Txt("${ar(page + 1)} من ${ar(count)}", 12, paper.dim, tall = 1.4f)
                    if (pace > 0 && chapter != null) Txt("بقي في الباب ${minutesWord(((next - page - 1) * pace / 60).coerceAtLeast(1))}", 12, paper.dim, tall = 1.4f)
                    if (s.int("showtime", 1) == 1) Txt(clock(s.sitting.seconds), 12, paper.dim, tall = 1.4f)
                }
            }
        }

        }
        val warm = s.int("warm")
        if (warm > 0) Canvas(Modifier.fillMaxSize()) { drawRect(Color(0xffFF8A1E).copy(warm / 100f * .26f), blendMode = if (paper.dark) BlendMode.SrcOver else BlendMode.Multiply) }
        if (s.int("ruler") == 1) FocusRuler(paper, size, tall)
        AnimatedVisibility(wayBack >= 0 && !chrome, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 44.dp), fadeIn() + slideInVertically { it }, fadeOut()) {
            Row(Modifier.background(P.night.copy(.94f), CircleShape).padding(start = 6.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.press { jump(wayBack, false) }.padding(horizontal = 14.dp, vertical = 12.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Icon(I.Undo, null, Modifier.size(19.dp), P.honey); Txt("عُد إلى ${ar(wayBack + 1)}", 14, Color.White, true) }
                Round(I.Close, "أخفِ", Color.White.copy(.7f), Color.Transparent, 40) { wayBack = -1 }
            }
        }
        OpeningCover(b, paper)
        // من لم يقرأ هنا من قبل يرى مرة واحدة كيف تُقلَب الورقة وأين الأدوات
        val teaching = newcomer && leafy && !b.pdf && !chrome && s.int("met") == 0
        if (teaching) FirstLook { s.set("met", 1) }
        AnimatedVisibility(trail == null && !chrome && !auto && !teaching && s.ward != null, Modifier.align(Alignment.BottomStart).navigationBarsPadding().padding(start = 12.dp, bottom = if (leafy) 5.dp else 36.dp), fadeIn(), fadeOut()) { WardPill(page, Modifier) }

        // اختصار اختياري، والسؤال متاح دائمًا من الأدوات
        AnimatedVisibility(trail == null && !chrome && !auto && !b.pdf && s.int("askCorner", 0) == 1, Modifier.align(Alignment.BottomEnd).navigationBarsPadding().padding(end = 12.dp, bottom = if (leafy) 5.dp else 36.dp), fadeIn(), fadeOut()) {
            Row(Modifier.press { asking = "" to "" }.shadow(if (paper.dark) 0.dp else 6.dp, CircleShape, ambientColor = P.night, spotColor = P.night).background(P.teal, CircleShape).padding(start = 11.dp, end = 14.dp, top = 6.dp, bottom = 6.dp).semantics(true) { contentDescription = "اسأل عن هذه الصفحة" }, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                Icon(I.Ask, null, Modifier.size(17.dp), P.honey); Txt("اسأل", 13, Color.White, true, tall = 1.35f)
            }
        }

        // ---------------- شريط التحديد: يظهر حين تُرفع الإصبع، بعيدًا عن النص المحدّد
        AnimatedVisibility(picking.now != null && !picking.busy, Modifier.align(if (picking.low) Alignment.TopCenter else Alignment.BottomCenter).systemBarsPadding().padding(vertical = 10.dp), fadeIn(tween(140)), fadeOut(tween(90))) {
            PickBar(b, picking, Modifier, { text -> asking = text to "" }) { p ->
                picking.clear()
                touched = Held(p.pages.getValue(p.a.page), p.a.para, p.a.at, p.a.page, p)
            }
        }
        androidx.activity.compose.BackHandler(picking.now != null) { picking.clear() }

        trail?.takeIf { !chrome }?.let { t ->
            Box(Modifier.align(Alignment.BottomCenter).navigationBarsPadding()) {
                ResultStrip(t, { selectResult(t.copy(selected = it)) },
                    { jump(t.origin.page, false, target = t.origin) }, { trail = null; mark = ""; searchTarget = null })
            }
        }
        // ---------------- أدوات القارئ
        AnimatedVisibility(chrome, Modifier.align(Alignment.TopCenter), slideInVertically { -it } + fadeIn(), slideOutVertically { -it } + fadeOut()) {
            Row(fill.dial(-.05f, (-14).dp).statusBarsPadding().padding(horizontal = 14.dp, vertical = 9.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) {
                Round(I.ArrowForward, "أغلق الكتاب", Color.White, Color.White.copy(.13f)) { n.back() }
                Column(Modifier.weight(1f)) {
                    Head(b.title, 16, Color.White, lines = 1)
                    Txt(b.author, 12, Color.White.copy(.78f), lines = 1, tall = 1.4f)
                }
                TimePill { panel = "time" }
                val on = page in s.markers(b)
                Round(if (on) I.Bookmark else I.BookmarkBorder, if (on) "أزل الفاصل" else "ضع فاصلًا", if (on) P.honey else Color.White, Color.White.copy(.13f)) { s.toggleMark(b, page) }
            }
        }
        AnimatedVisibility(chrome, Modifier.align(Alignment.BottomCenter), slideInVertically { it } + fadeIn(), slideOutVertically { it } + fadeOut()) {
            Column(fill.shadow(20.dp, RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp), ambientColor = P.night, spotColor = P.night).background(P.bg, RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)).navigationBarsPadding().padding(horizontal = 18.dp).padding(top = 14.dp, bottom = 8.dp), Arrangement.spacedBy(4.dp)) {
                ReadingShortcuts(b.pdf)
                var drag by remember { mutableFloatStateOf(-1f) }
                val shown = if (drag >= 0) drag.roundToInt() else page
                Row(fill.padding(horizontal = 4.dp, vertical = 3.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Txt(card?.toc?.filter { it.page <= shown + 1 }?.maxByOrNull { it.page }?.title ?: b.title, 14, P.ink, true, lines = 1, tall = 1.45f)
                        if (!b.pdf && count > 1) {
                            val after = card?.toc?.filter { it.page > shown + 1 }?.minOfOrNull { it.page }
                            val left = ((after ?: (count + 1)) - shown - 1).coerceAtLeast(1)
                            Txt((if (after != null) "بقي في الباب نحو " else "بقي في الكتاب نحو ") + (left * s.pace(b).let { if (it > 0) it else 75 } / 60).coerceAtLeast(1).let { if (it < 60) minutesWord(it).bent() else roughly(it) }, 12, P.muted, lines = 1, tall = 1.45f)
                        }
                    }
                    Txt("${ar(shown + 1)} من ${ar(count)}", 13, P.link, true, Modifier.press { panel = "jump" }.padding(horizontal = 8.dp))
                }
                if (count > 1) Slide(if (drag >= 0) drag else page.toFloat(), 0f..(count - 1).toFloat(), done = { if (drag >= 0) jump(drag.roundToInt()); drag = -1f }) { drag = it }
                Row(fill, Arrangement.SpaceBetween, Alignment.CenterVertically) {
                    Tool(if (b.sh > 0) "الفهرس" else "فواصلي", I.Toc) { panel = "toc" }
                    if (!b.pdf) Tool("بحث", I.Search) { panel = "find" }
                    if (!b.pdf) Column(Modifier.press { asking = "" to "" }.semantics(true) { contentDescription = "اسأل عن الصفحة" }, Arrangement.spacedBy(3.dp), Alignment.CenterHorizontally) {
                        Box(Modifier.size(46.dp).clip(CircleShape).dial(.5f, 23.dp, 0f, 5.dp, 18).border(1.3.dp, goldLeaf, CircleShape), Alignment.Center) { Icon(I.Ask, null, Modifier.size(22.dp), P.honey) }
                        Txt("اسأل", 11, P.link, true, lines = 1, tall = 1.3f)
                    }
                    Tool("المظهر", I.Palette) { panel = "look" }
                    Tool("فوائدي", I.EditNote) { n.ask("note", b) }
                }
            }
        }
        AnimatedVisibility(auto && !chrome, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 42.dp), fadeIn(), fadeOut()) {
            Row(Modifier.background(P.night.copy(.93f), CircleShape).padding(6.dp), Arrangement.spacedBy(4.dp), Alignment.CenterVertically) {
                Round(I.Remove, "أبطأ", Color.White, Color.Transparent, 42) { s.set("rate", (s.int("rate", 4) - 1).coerceAtLeast(0)) }
                Txt("السرعة ${ar(s.int("rate", 4) + 1)}", 14, Color.White, true)
                Round(I.Add, "أسرع", Color.White, Color.Transparent, 42) { s.set("rate", (s.int("rate", 4) + 1).coerceAtMost(14)) }
                Round(I.Stop, "أوقف التمرير", P.honey, Color.Transparent, 42) { auto = false }
            }
        }
        AnimatedVisibility(cheer, Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 16.dp), slideInVertically { -it * 2 } + fadeIn(), slideOutVertically { -it * 2 } + fadeOut()) {
            Row(Modifier.shadow(14.dp, CircleShape).background(goldLeaf, CircleShape).padding(horizontal = 22.dp, vertical = 11.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Icon(I.HourglassBottom, null, Modifier.size(20.dp), tint = Color(0xff3A2903)); Head("اكتمل وِردك اليوم", 17, Color(0xff3A2903))
            }
        }
        AnimatedVisibility(s.sitting.asleep, Modifier.align(Alignment.Center), fadeIn(), fadeOut()) {
            Column(Modifier.padding(30.dp).background(P.night.copy(.96f), round).padding(26.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                TurningGlass(Modifier.size(48.dp, 77.dp)); Head("أوقفنا العدّاد", 19, Color.White); Txt("المس الصفحة لتكمل القراءة", 15, Color.White.copy(.8f))
            }
        }
    }

    // ---------------- الألواح
    when (panel) {
        "look" -> Look(b, info, auto, { if (!flow) s.set("mode", 2); auto = !auto; chrome = false; panel = "" }) { panel = ""; chrome = false }
        "time" -> SittingSheet(b) { panel = "" }
        "toc" -> Sheet(if (b.sh > 0) "الفهرس" else "فواصلي", { panel = "" }) {
            val marked = s.markers(b)
            val mine = s.quotes.filter { it.optString("b") == b.id }.sortedBy { it.optInt("p") }
            var side2 by remember { mutableIntStateOf(0) }
            if (mine.isNotEmpty()) Chips(listOf(if (b.sh > 0) "الفهرس" else "فواصلي", "مقتطفاتك منه ${ar(mine.size)}"), side2) { side2 = it }
            if (side2 == 1) {
                mine.forEach { q ->
                    Tile(act = {
                        val i = q.optInt("p")
                        jump(i, highlight = q.optString("x"), target = Spot(i, q.optInt("q"), q.optInt("s").coerceAtLeast(0)))
                    }, gap = 5, color = P.cream) {
                        Excerpt(q.optString("x"), 17, 3, 1.8f)
                        Txt(q.optString("n"), 12, P.amber)
                    }
                }
                return@Sheet
            }
            if (marked.isNotEmpty()) { Head("فواصلك", 16); Chips(marked.map { "ص ${ar(it + 1)}" }, marked.indexOf(page)) { jump(marked[it]) } }
            if (b.sh == 0) {
                if (marked.isEmpty()) Txt("المس علامة الفاصل أعلى الصفحة لتعود إليها من هنا.", 15, P.muted)
                Big(if (page in marked) "أزل فاصل هذه الصفحة" else "احفظ موضع هذه الصفحة", I.BookmarkBorder) { s.toggleMark(b, page) }
                return@Sheet
            }
            card?.let { k ->
                if (k.volumes.size > 1) Chips(k.volumes.map { (t, _) -> if (t.all(Char::isDigit)) "الجزء ${ar(t)}" else t }, k.volumes.indexOfLast { it.second <= page + 1 }) { jump(k.volumes[it].second - 1) }
                Contents(b, k, page + 1) { jump(it - 1) }
            } ?: Wait("نجلب الفهرس")
        }
        "find" -> BookSearch(b, texts, trail?.let { it.stops[it.selected].text }.orEmpty(), { panel = "" }) { list, i ->
            selectResult(SearchTrail(list, i, trail?.origin ?: if (leafy) spot else Spot(page, 0, 0)))
        }
        "jump" -> Sheet("انتقل إلى صفحة", { panel = "" }) {
            var t by remember { mutableStateOf("") }
            if (b.sh > 0) {
                val vols = card?.volumes.orEmpty()
                var v by remember { mutableIntStateOf(vols.indexOfLast { it.second <= page + 1 }.coerceAtLeast(0)) }
                var q by remember { mutableStateOf("") }
                Head("بحسب الكتاب المطبوع", 16)
                if (vols.size > 1) Chips(vols.map { (x, _) -> if (x.all(Char::isDigit)) "ج ${ar(x)}" else x }, v) { v = it }
                Field(q, "رقم الصفحة المطبوعة", 5, keyboard = KeyboardType.Number) { x -> q = x.filter(Char::isDigit) }
                Big("اذهب إليها", enabled = q.isNotBlank()) { scope.launch { val x = runCatching { Shamela.printed(b.sh, vols.getOrNull(v)?.first ?: info?.part?.ifBlank { "0" } ?: "0", q.toInt()) }.getOrNull(); if (x != null && x > 0) jump(x - 1) else s.notice = "لم نجد هذه الصفحة" } }
                HorizontalDivider(color = P.line)
                Head("بحسب ترقيم التطبيق", 16)
            }
            Field(t, "من ١ إلى ${ar(count)}", 6, keyboard = KeyboardType.Number) { v -> t = v.filter(Char::isDigit) }
            Big("انتقل", enabled = (t.toIntOrNull() ?: 0) in 1..count) { jump(t.toInt() - 1) }
        }
    }
    touched?.let { h -> PassageSheet(b, h.page, h.para, h.at, h.index, h.pick, { text, how -> touched = null; asking = text to how }) { touched = null } }
    asking?.let { (pickText, how) ->
        val here = info ?: if (b.sh == 0) local(page) else null
        AskSheet(b, page, here?.place.orEmpty(), pickText, if (b.sh == 0) texts.getOrNull(page).orEmpty() else "", how, { asking = null }) { c ->
            asking = null
            jump(if (c.page > 0) c.page - 1 else page, highlight = c.quote)
        }
    }
    footnote?.let { FootnoteSheet(it) { footnote = null } }
    if (narrator > 0) NarratorSheet(narrator) { narrator = 0 }
    if (panel == "end") Sheet("", { panel = "" }) { Finish(b, 0) }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WindowInsets.Companion.systemBarsIgnoringVisibilityPadding() = WindowInsets.systemBarsIgnoringVisibility.asPaddingValues()

fun split(text: String): List<String> {
    val out = ArrayList<String>()
    val now = StringBuilder()
    text.replace("\r", "").split('\n').flatMap { if (it.length > 1400) it.chunked(1300) else listOf(it) }.forEach { line ->
        if (now.length + line.length > 1500 && now.isNotBlank()) { out.add(now.toString().trim()); now.clear() }
        now.append(line).append('\n')
    }
    if (now.isNotBlank()) out.add(now.toString().trim())
    return out
}

@Composable
private fun Tool(title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, act: () -> Unit) {
    Column(Modifier.widthIn(min = 48.dp).press(act = act).padding(vertical = 6.dp, horizontal = 2.dp), Arrangement.spacedBy(3.dp), Alignment.CenterHorizontally) {
        Icon(icon, null, Modifier.size(22.dp), P.link)
        Txt(title, 11, P.muted, lines = 1, tall = 1.3f)
    }
}

/** ساعة رملية صغيرة يجري رملها مع الجلسة. */
@Composable
private fun TimePill(act: () -> Unit) {
    val s = lib
    val t by seconds(!s.sitting.asleep)
    val g = myGlass()
    Row(Modifier.press(act = act).background(Color.White.copy(.13f), CircleShape).padding(start = 9.dp, end = 13.dp, top = 5.dp, bottom = 5.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        Canvas(Modifier.size(20.dp, 32.dp)) { hourglass(g, (s.minutes.toFloat() / s.goal).coerceIn(0f, 1f), t, !s.sitting.asleep, glow = -1f) }
        Head(clock(s.sitting.seconds), 15, Color.White, tall = 1.25f)
    }
}

@Composable
private fun ShamelaPage(
    b: Book, i: Int, marks: Boolean, paper: Paper, face: FontFamily, size: Int, tall: Float, side: Int, even: Boolean, mod: Modifier, mark: String, picking: Picking, board: Board,
    hold: (Held) -> Unit, pick: (ShPage, Int, Int) -> Boolean, tap: (Float, Int) -> Unit
) {
    val s = lib
    var page by remember(i, marks) { mutableStateOf<ShPage?>(null) }
    var error by remember(i) { mutableStateOf("") }
    var go by remember(i) { mutableIntStateOf(0) }
    LaunchedEffect(i, marks, go) {
        try { page = Shamela.page(b.sh, i + 1, marks); error = "" } catch (e: CancellationException) { throw e } catch (e: Exception) { error = message(e) }
    }
    Column(mod.padding(horizontal = side.dp, vertical = 8.dp)) {
        val p = page
        if (error.isNotEmpty() && p == null) Box(fill.padding(vertical = 60.dp), Alignment.Center) { Lost(error, paper.fg, paper.dim) { go++ } }
        else if (p == null) Column(fill) { Lines(paper); SlowNote("تُجلب الصفحة", paper.dim, fill.padding(top = 20.dp)) }
        else if (p.paras.isEmpty()) Txt("صفحة بلا نص في هذه النسخة.", 15, paper.dim, mod = fill.padding(vertical = 80.dp), center = true)
        else {
            var foot = false
            p.paras.forEachIndexed { k, para ->
                if (para.foot && !foot) { foot = true; Box(Modifier.padding(vertical = 12.dp).width(110.dp).height(1.dp).background(paper.dim.copy(.5f))) }
                Paragraph(para, paper, face, size, tall, even, s.quotesAt(b, i, k), p, i, k, picking, board, { at -> hold(Held(p, k, at, i)) }, { at -> pick(p, k, at) }, mark, tap)
            }
        }
    }
}

/** أسطر باهتة مكان النص حتى يصل. */
@Composable
private fun Lines(paper: Paper) {
    val turn = rememberInfiniteTransition(label = "lines")
    val a by turn.animateFloat(.08f, .20f, infiniteRepeatable(tween(850), RepeatMode.Reverse), label = "a")
    Canvas(fill.height(520.dp)) {
        val gap = 38.dp.toPx()
        for (k in 0..12) {
            val w = size.width * (if (k % 4 == 3) .55f else 1f - (k * 7 % 5) * .012f)
            drawRoundRect(paper.fg.copy(a), Offset(size.width - w, k * gap + 14.dp.toPx()), androidx.compose.ui.geometry.Size(w, 11.dp.toPx()), androidx.compose.ui.geometry.CornerRadius(20f))
        }
    }
}

@Composable
private fun Paragraph(p: Para, paper: Paper, face: FontFamily, size: Int, tall: Float, even: Boolean, kept: List<org.json.JSONObject>, from: ShPage, index: Int, para: Int, k: Picking, board: Board, hold: (Int) -> Unit, pick: (Int) -> Boolean, mark: String, tap: (Float, Int) -> Unit) {
    val touch = LocalHapticFeedback.current
    val text = remember(p, paper, kept, mark) {
        val lit = if (mark.isBlank()) null else printedMatch(p.text, normalize(mark)) ?: locate(mark, p.text)
        if (kept.isEmpty() && lit == null) styled(p, paper)
        else buildAnnotatedString { append(styled(p, paper)); if (lit != null) addStyle(SpanStyle(background = P.gold.copy(if (paper.dark) .30f else .34f)), lit.first, lit.last + 1); layers(kept, p.text).forEach { (r, c) -> addStyle(SpanStyle(background = inks[c].copy(if (paper.dark) .28f else .42f)), r.first, r.last + 1) } }
    }
    var shape by remember { mutableStateOf<TextLayoutResult?>(null) }
    val pickNow by rememberUpdatedState(pick)
    val z = if (p.foot) size * .78f else if (p.head) size * 1.12f else size.toFloat()
    val holdNow by rememberUpdatedState(hold)
    val tapNow by rememberUpdatedState(tap)
    val me = remember(from, index, para) { Shown(from, index, para) }
    DisposableEffect(me) { val key = index to para; board.all[key] = me; onDispose { if (board.all[key] === me) board.all.remove(key) } }
    val meNow by rememberUpdatedState(me)
    SideEffect { if (me.layout == null) me.layout = shape }
    val gripped by remember(index, para) { derivedStateOf { k.now?.let { it.a.page == index && it.a.para == para || it.z.page == index && it.z.para == para } == true } }
    fun root(o: Offset) = o + (meNow.at?.takeIf { it.isAttached }?.positionInRoot() ?: Offset.Zero)
    fun low(o: Offset) { k.low = meNow.at?.takeIf { it.isAttached }?.let { root(o).y > it.findRootCoordinates().size.height * .58f } == true }
    Text(
        text, fill.zIndex(if (gripped) 1f else 0f).padding(vertical = (size * .26f).dp)
            .pointerInput(Unit) { detectTapGestures(onTap = { low(it); if (k.now != null) { if (k.dismiss()) tapNow(it.x, this.size.width) } else if (shape?.let { l -> pickNow(l.getOffsetForPosition(it)) } != true) tapNow(it.x, this.size.width) }) }
            .pointerInput(Unit) {
                detectDragGesturesAfterLongPress(onDragStart = { o ->
                    shape?.let { l -> touch.performHapticFeedback(HapticFeedbackType.LongPress); low(o); k.begin(meNow.page, meNow.index, meNow.para, l.getOffsetForPosition(o)) }
                }, onDragEnd = { k.drop() }, onDragCancel = { k.drop() }) { c, _ ->
                    c.consume(); low(c.position)
                    board.find(root(c.position))?.let { (s, at, _) -> k.reach(s.page, s.index, s.para, at) }
                }
            }
            .onGloballyPositioned { me.at = it }
            .drawWithContent {
                drawContent()
                val l = shape
                val p = k.now
                if (l != null && p != null && l.layoutInput.text.text == me.page.paras[me.para].text) {
                    p.within(index, para)?.let { r -> drawPath(inkPath(l, r), pickInk.copy(if (paper.dark) .40f else .26f)) }
                    if (p.a.page == index && p.a.para == para) grip(rim(l, p.a.at, false), Offset.Zero, density)
                    if (p.z.page == index && p.z.para == para) grip(rim(l, p.z.at, true), Offset.Zero, density)
                }
            }
            .semantics { customActions = listOf(CustomAccessibilityAction("خيارات الفقرة") { holdNow(-1); true }) },
        color = if (p.foot) paper.dim else if (p.head) paper.lead else paper.fg, fontFamily = face, fontSize = z.sp, lineHeight = (z * tall).sp,
        fontWeight = if (p.head) FontWeight.Bold else FontWeight.Normal,
        onTextLayout = { shape = it; me.layout = it }, style = TextStyle(textDirection = TextDirection.ContentOrRtl, textAlign = if (p.head) TextAlign.Center else if (even) TextAlign.Justify else TextAlign.Start, lineBreak = LineBreak.Paragraph)
    )
}

@Composable
private fun Finish(b: Book, side: Int) {
    val s = lib
    val n = nav
    Column(fill.padding(horizontal = side.dp, vertical = 30.dp), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
        val g = myGlass()
        Cased(124, 168) { Canvas(Modifier.size(90.dp, 145.dp)) { hourglass(g, 1f, 0f, false) } }
        Head("هذه آخر صفحة", 18, P.gold)
        if (!s.done(b)) Big("ختمت الكتاب", I.TaskAlt, kind = 2) { s.finish(b, true); n.back(); n.open("finished", b) }
        else Txt("ختمت هذا الكتاب من قبل", 15, P.gold)
    }
}

@Composable
private fun Look(b: Book, page: ShPage?, auto: Boolean, roll: () -> Unit, close: () -> Unit) {
    val s = lib
    Sheet("مظهر الصفحة", close) {
        var tab by remember { mutableIntStateOf(0) }
        val tabs = if (b.pdf) listOf("الورق", "القراءة", "الإضاءة") else listOf("المظهر", "الخط", "القراءة", "الإضاءة")
        Row(fill.background(P.soft, CircleShape).padding(4.dp)) {
            tabs.forEachIndexed { i, label ->
                val on = tab == i
                Box(Modifier.weight(1f).press { tab = i }.semantics { selected = on }
                    .background(if (on) P.teal else Color.Transparent, CircleShape).heightIn(min = 42.dp), Alignment.Center) {
                    Txt(label, 14, if (on) Color.White else P.link, true)
                }
            }
        }
        if (!b.pdf && tab <= 1) PaperPreview(page)
        if (tab == 0) {
            if (!b.pdf) {
                PaperChoices()
                Head("لون الورق", 16)
            }
        Row(fill.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally)) {
            papers.forEachIndexed { i, p ->
                val on = s.int("paper", 1) == i
                Column(Modifier.press { s.set("paper", i) }, Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) {
                    Box(Modifier.size(56.dp, 66.dp).background(p.bg, RoundedCornerShape(16.dp)).border(if (on) 3.dp else 1.dp, if (on) P.gold else P.line, RoundedCornerShape(16.dp)), Alignment.Center) { Txt("نص", 19, p.fg, font = Taha) }
                    Txt(p.name, 13, if (on) P.link else P.muted, on)
                }
            }
        }
            if (!b.pdf) PaperMemory()
            Big("متابعة القراءة", I.AutoStories, act = close)
            return@Sheet
        }
        if (!b.pdf && tab == 1) {
            Setting("حجم الخط", s.int("size", 21), 15..40) { s.set("size", it) }
            Head("الخط", 16)
            Chips(listOf("عثمان طه", "نسخ", "شهرزاد", "بلكس"), s.int("type")) { s.set("type", it) }
            Setting("تباعد الأسطر", s.int("tall", 20), 15..26) { s.set("tall", it) }
            Setting("الهامش", s.int("side", 24), 12..44) { s.set("side", it) }
            Toggle("محاذاة السطور من الجهتين", s.int("even", 1) == 1) { s.set("even", if (it) 1 else 0) }
            PaperMemory()
            Big("متابعة القراءة", I.AutoStories, act = close)
            return@Sheet
        }
        if (tab == tabs.lastIndex - 1) {
        if (!b.pdf) {
            Head("التقليب", 16)
            Chips(listOf("كتاب يُقلَّب", "صفحة صفحة", "نص متصل"), s.int("mode", 0)) { s.set("mode", it) }
            if (b.sh > 0) Toggle("إظهار التشكيل", s.int("vowels", 1) == 1) { s.set("vowels", if (it) 1 else 0) }
            Toggle("زرّ اسأل في هامش الكتاب", s.int("askCorner") == 1) { s.set("askCorner", if (it) 1 else 0) }
        }
        if (b.pdf) Chips(listOf("كتاب يُقلَّب", "صفحة تُكبَّر"), s.int("pdfmode", 0)) { s.set("pdfmode", it) }
        if (s.int("mode", 0) == 0 && !b.pdf) Toggle("إطار الصفحة وترويساتها", s.int("frame", 1) == 1) { s.set("frame", if (it) 1 else 0) }
        if (s.int(if (b.pdf) "pdfmode" else "mode", 0) == 0) Toggle("صوت الورق عند التقليب", s.int("rustle", 1) == 1) { s.set("rustle", if (it) 1 else 0) }
        Toggle("مسطرة تركيز", s.int("ruler") == 1) { s.set("ruler", if (it) 1 else 0) }
        if (!b.pdf) Big(if (auto) "أوقف التمرير التلقائي" else "مرّر النص تلقائيًّا", if (auto) I.PauseCircle else I.PlayCircle, kind = 1, act = roll)
        Toggle("إظهار وقت الجلسة أسفل الصفحة", s.int("showtime", 1) == 1) { s.set("showtime", if (it) 1 else 0) }
        Txt("زرّا الصوت يقلّبان الصفحات.", 13, P.muted)
        } else {
            Toggle("إضاءة خاصة بالقراءة", s.int("light", -1) >= 0) { s.set("light", if (it) 45 else -1) }
            if (s.int("light", -1) >= 0) Slide(s.int("light").toFloat(), 1f..100f) { s.set("light", it.roundToInt()) }
            Head("دفء الشاشة", 16)
            Slide(s.int("warm").toFloat(), 0f..100f) { s.set("warm", it.roundToInt()) }
        }
        Big("متابعة القراءة", I.AutoStories, act = close)
    }
}

@Composable
fun Toggle(title: String, on: Boolean, change: (Boolean) -> Unit) {
    Row(fill.heightIn(min = 52.dp).toggleable2(on, change), verticalAlignment = Alignment.CenterVertically) {
        Txt(title, 15, mod = Modifier.weight(1f))
        Switch(on, null, colors = SwitchDefaults.colors(checkedTrackColor = P.teal, checkedThumbColor = Color.White, uncheckedTrackColor = P.soft, uncheckedBorderColor = P.line, uncheckedThumbColor = P.muted))
    }
}

private fun Modifier.toggleable2(on: Boolean, change: (Boolean) -> Unit) = clickable(role = Role.Switch) { change(!on) }.semantics { toggleableState = if (on) androidx.compose.ui.state.ToggleableState.On else androidx.compose.ui.state.ToggleableState.Off }

@Composable
private fun Setting(title: String, value: Int, range: IntRange, change: (Int) -> Unit) {
    Row(fill, verticalAlignment = Alignment.CenterVertically) {
        Txt(title, 15, mod = Modifier.weight(1f))
        Round(I.Remove, "أنقص $title", size = 40) { change((value - 1).coerceIn(range)) }
        Head(ar(value), 17, mod = Modifier.width(46.dp), center = true)
        Round(I.Add, "زِد $title", size = 40) { change((value + 1).coerceIn(range)) }
    }
}

@Composable
private fun SittingSheet(b: Book, close: () -> Unit) {
    val s = lib
    Sheet("جلستك الآن", close) {
        val orbit = DailyOrbit(s.goal, s.minutes, s.sitting.seconds % 60)
        val g = myGlass()
        Column(fill.clip(RoundedCornerShape(26.dp)).clockHorizon(s.sky, .72f, words = Rect(0f,.5f,1f,1f), moon = Offset(.13f,.17f), lowSun = false).padding(14.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            Canvas(Modifier.size(178.dp).orbitDial(s.sky, { orbit.fraction }, { orbit.fraction })) {
                inset(0f, size.height * .115f) { hourglass(g, orbit.fraction, 0f, false, glow = 1f) }
            }
            Head(clock(s.sitting.seconds), 35, Color.White, tall = 1.35f)
            Txt(b.title, 14, Color.White, true, lines = 2, center = true)
            Spacer(Modifier.height(10.dp))
            OrbitStrip(orbit, false, false) {}
        }
        s.nextReward()?.let { reward ->
            Txt(reward.label, 15, P.link, true)
            Meter(reward.fraction)
        }
        Row(fill, Arrangement.SpaceEvenly) {
            Fact(ar(s.sitting.pages), "صفحات الجلسة")
            if (s.speed > 0) Fact(ar(s.speed), "كلمة في الدقيقة")
            if (s.pace(b) > 0) Fact(clock(s.pace(b)), "للصفحة الواحدة")
        }
        Txt("يتوقّف العدّ عند فتح القوائم أو مغادرة الكتاب وبعد ثلاث دقائق من السكون.", 14, P.muted)
        Big("تابع القراءة", I.MenuBook) { close() }
    }
}

@Composable
@OptIn(ExperimentalFoundationApi::class)
fun PdfPage(f: File, index: Int, night: Boolean, tap: (Float, Int) -> Unit) {
    var bitmap by remember { mutableStateOf<ImageBitmap?>(null) }
    var fail by remember { mutableStateOf(false) }
    var zoom by remember { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    LaunchedEffect(f, index) {
        try {
            bitmap = withContext(Dispatchers.IO) {
                PdfRenderer(ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY)).use { r ->
                    r.openPage(index).use { p ->
                        val scale = 2050f / maxOf(p.width, p.height)
                        val b = Bitmap.createBitmap((p.width * scale).toInt().coerceAtLeast(1), (p.height * scale).toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
                        b.eraseColor(android.graphics.Color.WHITE)
                        p.render(b, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        b.asImageBitmap()
                    }
                }
            }
        } catch (e: CancellationException) { throw e } catch (_: Exception) { fail = true }
    }
    val tapNow by rememberUpdatedState(tap)
    if (fail) Box(Modifier.fillMaxSize(), Alignment.Center) { Txt("تعذّر رسم هذه الصفحة", color = P.muted) }
    else if (bitmap == null) Box(Modifier.fillMaxSize(), Alignment.Center) { Cased(80, 80, 40) { TurningGlass(Modifier.size(38.dp, 60.dp)) } }
    else BoxWithConstraints(Modifier.fillMaxSize().clipToBounds()) {
        val w = constraints.maxWidth
        val h = constraints.maxHeight
        val state = rememberTransformableState { scale, pan, _ ->
            zoom = (zoom * scale).coerceIn(1f, 4f)
            val dx = w * (zoom - 1) / 2
            val dy = h * (zoom - 1) / 2
            offset = Offset((offset.x + pan.x).coerceIn(-dx, dx), (offset.y + pan.y).coerceIn(-dy, dy))
        }
        val invert = ColorMatrix(floatArrayOf(-1f, 0f, 0f, 0f, 255f, 0f, -1f, 0f, 0f, 255f, 0f, 0f, -1f, 0f, 255f, 0f, 0f, 0f, 1f, 0f))
        Image(
            bitmap!!, "صفحة " + ar(index + 1),
            Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures(onDoubleTap = { if (zoom > 1f) { zoom = 1f; offset = Offset.Zero } else zoom = 2f }, onTap = { tapNow(it.x, this.size.width) }) }
                .transformable(state, canPan = { zoom > 1f }).graphicsLayer { scaleX = zoom; scaleY = zoom; translationX = offset.x; translationY = offset.y },
            contentScale = ContentScale.Fit, colorFilter = if (night) ColorFilter.colorMatrix(invert) else null
        )
    }
}

/** شريط مضاء حول أسطر قليلة، يُسحب من طرفه. */
@Composable
private fun BoxScope.FocusRuler(paper: Paper, size: Int, tall: Float) {
    var y by rememberSaveable { mutableFloatStateOf(.34f) }
    val density = LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val h = constraints.maxHeight.toFloat()
        val band = with(density) { (size * tall * 3.2f).sp.toPx() }
        Canvas(Modifier.fillMaxSize()) {
            val a = y * h
            val veil = paper.bg.copy(.80f)
            drawRect(veil, size = androidx.compose.ui.geometry.Size(this.size.width, a))
            drawRect(veil, Offset(0f, a + band), androidx.compose.ui.geometry.Size(this.size.width, h - a - band))
            drawLine(P.gold.copy(.7f), Offset(0f, a), Offset(this.size.width, a), 1.5f); drawLine(P.gold.copy(.7f), Offset(0f, a + band), Offset(this.size.width, a + band), 1.5f)
        }
        Box(Modifier.align(Alignment.TopEnd).offset { androidx.compose.ui.unit.IntOffset(0, (y * h + band / 2 - 24 * density.density).toInt()) }.size(30.dp, 48.dp).background(P.gold, RoundedCornerShape(topEnd = 14.dp, bottomEnd = 14.dp)).pointerInput(h) { detectDragGestures { c, d -> c.consume(); y = (y + d.y / h).coerceIn(.06f, .80f) } }.semantics { contentDescription = "حرّك المسطرة" }, Alignment.Center) { Icon(I.ExpandMore, null, Modifier.size(18.dp), P.night) }
    }
}

/** الغلاف ينفتح حول كعبه الأيمن وتظهر الصفحة تحته. */
@Composable
private fun OpeningCover(b: Book, paper: Paper) {
    var gone by rememberSaveable { mutableStateOf(false) }
    if (gone) return
    val a = remember { Animatable(0f) }
    LaunchedEffect(Unit) { delay(160); a.animateTo(1f, tween(880, easing = CubicBezierEasing(.45f, .05f, .25f, 1f))); gone = true }
    val v = a.value
    Box(Modifier.fillMaxSize().background(Color.Black.copy(.30f * (1 - v)))) {
        val c = leather(b)
        Box(Modifier.fillMaxSize().graphicsLayer { transformOrigin = TransformOrigin(1f, .5f); rotationY = 104f * v; cameraDistance = 22f * density; alpha = if (v > .86f) (1 - v) / .14f else 1f }
            .background(if (v < .86f) Brush.linearGradient(listOf(lerp(c, Color.White, .10f), c, lerp(c, Color.Black, .25f))) else SolidColor(lerp(paper.bg, Color.Black, .06f))).drawBehind { drawRect(Grain.weave) }, Alignment.Center) {
            if (v < .86f) Binding(b, Modifier.fillMaxWidth(.74f))
        }
    }
}
