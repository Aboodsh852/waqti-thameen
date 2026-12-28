package app.waqti.thameen

import android.animation.ValueAnimator
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.pager.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*
import kotlinx.coroutines.launch

/** ما يأخذه شريط «التالي» من أسفل الصفحات. */
private val BAR = 104.dp

private enum class Stop { INITIATIVE, PLACE, LIKES, READER, GOAL }

/** أول فتح بعد الافتتاحية: المبادرة، ثم ركوة ومحبرة، ثم سؤالان عن ميول القارئ، ثم وِرده. ومن عاد إليها [again] من «عن وقتي ثمين» رأى التعريف وحده. */
@Composable
fun Intro(again: Boolean = false, begin: () -> Unit) =
    Stops(if (again) listOf(Stop.INITIATIVE, Stop.PLACE) else Stop.entries.toList()) { begin() }

/** السؤالان وحدهما: بعد الدخول، أو حين يريد القارئ تغيير ما قاله. */
@Composable
fun TastePages() {
    val s = lib
    val n = nav
    Stops(listOf(Stop.LIKES, Stop.READER)) { told ->
        n.back()
        if (told && (n.tab != 0 || n.stack.isNotEmpty())) s.notice = "كتبك المقترحة في صفحة «اليوم»"
    }
}

/** السماء ثابتة، والصفحات تمرّ فوقها. [done] يعرف هل قال القارئ شيئًا من ميوله. */
@Composable
private fun Stops(pages: List<Stop>, done: (told: Boolean) -> Unit) {
    val s = lib
    val pager = rememberPagerState { pages.size }
    val scope = rememberCoroutineScope()
    var likes by rememberSaveable { mutableIntStateOf(s.taste.likes.sumOf { 1 shl it }) }
    var reader by rememberSaveable { mutableIntStateOf(s.taste.reader) }
    var span by rememberSaveable { mutableIntStateOf(s.taste.span) }
    val asks = Stop.LIKES in pages
    val goal = pages.indexOf(Stop.GOAL)
    fun to(page: Int) { scope.launch { pager.animateScrollToPage(page, animationSpec = tween(520, easing = FastOutSlowInEasing)) } }
    fun finish() {
        val t = Taste(halls.indices.filter { likes shr it and 1 == 1 }.toSet(), reader, span)
        if (asks && (t.told || s.taste.told)) s.tell(t)
        done(t.told)
    }
    BackHandler(pager.currentPage > 0) { to(pager.currentPage - 1) }
    Box(Modifier.fillMaxSize().openingSky(s.sky)) {
        HorizontalPager(pager, Modifier.fillMaxSize()) { page ->
            when (pages[page]) {
                Stop.INITIATIVE -> InitiativePage()
                Stop.PLACE -> PlacePage()
                Stop.LIKES -> LikesPage(likes) { likes = likes xor (1 shl it) }
                Stop.READER -> ReaderPage(reader, span, { reader = if (reader == it) 0 else it }) { span = it }
                Stop.GOAL -> Welcome { finish() }
            }
        }
        val at = pages[pager.currentPage]
        // في صفحة الهدف زرّها وحده
        val left = { if (goal < 0) 0f else ((pager.currentPage + pager.currentPageOffsetFraction - (goal - 1)) * 2f).coerceIn(0f, 1f) }
        if (at != Stop.GOAL) {
            // «تخطَّ» يتجاوز التعريف إلى السؤالين، ثم السؤالين إلى الوِرد. ومن فتحها بنفسه يغلقها.
            val told = at == Stop.INITIATIVE || at == Stop.PLACE
            val leave = if (goal < 0 && (told || s.taste.told)) "أغلق" else "تخطَّ"
            Box(fill.graphicsLayer { alpha = 1f - left() }.statusBarsPadding().padding(horizontal = 14.dp, vertical = 6.dp)) {
                Txt(leave, 14, Color.White.copy(.86f), true, Modifier.align(Alignment.TopEnd).press { if (goal < 0) done(false) else to(if (told) pages.indexOf(Stop.LIKES) else goal) }.padding(horizontal = 14.dp, vertical = 10.dp))
            }
            Column(
                Modifier.align(Alignment.BottomCenter).graphicsLayer { alpha = 1f - left() }.navigationBarsPadding().widthIn(max = 402.dp).fillMaxWidth().padding(horizontal = 24.dp).padding(bottom = 18.dp),
                Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally
            ) {
                Dots(pages.size, pager.currentPage)
                val end = pager.currentPage == pages.lastIndex
                Big(if (!end) "التالي" else if (asks) "اقترح لي كتبًا" else "تمّ", kind = 2) { if (end) finish() else to(pager.currentPage + 1) }
            }
        }
    }
}

/** سؤال في صفحة: عنوانه، ثم ما يُختار منه. ما ضاق عنه المكان يُمرَّر. */
@Composable
private fun Question(title: String, line: String, choices: @Composable ColumnScope.(wide: Boolean, short: Boolean) -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing).padding(bottom = BAR)) {
        val h = maxHeight
        val wide = maxWidth >= 600.dp
        val short = h < 480.dp
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).heightIn(min = h).padding(horizontal = 22.dp).padding(top = if (short) 6.dp else 46.dp, bottom = 6.dp),
            Arrangement.spacedBy(if (short) 8.dp else 12.dp, Alignment.CenterVertically), Alignment.CenterHorizontally
        ) {
            Head(title, if (short) 24 else 29, P.honey, Modifier.semantics { heading() }, center = true, tall = 1.45f)
            if (!short) Txt(line, 15, Color.White.copy(.88f), center = true, mod = Modifier.padding(bottom = 6.dp))
            Column(Modifier.widthIn(max = if (wide) 760.dp else 460.dp), Arrangement.spacedBy(if (short) 8.dp else 10.dp), Alignment.CenterHorizontally) { choices(wide, short) }
        }
    }
}

@Composable
private fun LikesPage(likes: Int, toggle: (Int) -> Unit) = Question("ماذا تحب أن تقرأ؟", "اختر ما شئت، فنقترح لك كتبًا منه") { wide, short ->
    likings.indices.chunked(if (wide) 4 else 2).forEach { row ->
        Row(fill, Arrangement.spacedBy(if (short) 8.dp else 10.dp)) {
            row.forEach { i ->
                val on = likes shr i and 1 == 1
                Option(likings[i].title, if (short) "" else likings[i].line, likings[i].icon, on, Modifier.weight(1f).heightIn(min = if (short) 50.dp else 74.dp).semantics { toggleableState = androidx.compose.ui.state.ToggleableState(on) }) { toggle(i) }
            }
        }
    }
}

@Composable
private fun ReaderPage(reader: Int, span: Int, read: (Int) -> Unit, last: (Int) -> Unit) = Question("أي قارئ أنت؟", "لنقترح ما يناسبك، لا ما يثقل عليك") { wide, short ->
    val icons = listOf(I.Plant, I.AutoStories, I.LocalLibrary)
    @Composable fun one(i: Int, mod: Modifier) = Option(readers[i].first, if (short) "" else readers[i].second, icons[i], reader == i + 1, mod.heightIn(min = if (short) 50.dp else 68.dp).semantics { selected = reader == i + 1 }) { read(i + 1) }
    if (wide) Row(fill, Arrangement.spacedBy(10.dp)) { readers.indices.forEach { one(it, Modifier.weight(1f)) } } else readers.indices.forEach { one(it, fill) }
    Head("وأي كتاب يناسبك الآن؟", if (short) 18 else 21, P.honey, Modifier.padding(top = if (short) 2.dp else 14.dp).semantics { heading() }, center = true)
    Row(Modifier.widthIn(max = 520.dp).fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
        listOf("يُختم في أيام" to 1, "يصحبني أسابيع" to 2, "لا فرق" to 0).forEach { (title, v) ->
            val on = span == v
            val back by animateColorAsState2(if (on) Color(0xff11737B) else P.night.copy(.42f))
            Box(
                Modifier.weight(if (v == 0) .8f else 1.1f).heightIn(min = 48.dp).press { last(v) }.clip(CircleShape).background(back).border(1.3.dp, if (on) P.honey else Color.White.copy(.13f), CircleShape)
                    .padding(horizontal = 6.dp, vertical = 8.dp).semantics(true) { selected = on }, Alignment.Center
            ) { Txt(title, 14, Color.White, on, center = true, tall = 1.4f) }
        }
    }
}

/** ما يُختار: أيقونته، وتصير علامة ذهبية حين يُختار. */
@Composable
private fun Option(title: String, line: String, icon: ImageVector, on: Boolean, mod: Modifier, act: () -> Unit) {
    val shape = RoundedCornerShape(20.dp)
    val back by animateColorAsState2(if (on) Color(0xff11737B) else P.night.copy(.42f))
    val edge by animateColorAsState2(if (on) P.honey else Color.White.copy(.13f))
    Row(mod.press(act = act).clip(shape).background(back).border(1.3.dp, edge, shape).padding(horizontal = 12.dp, vertical = 10.dp).semantics(true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Box(Modifier.size(34.dp).then(if (on) Modifier.background(goldLeaf, CircleShape) else Modifier.border(1.1.dp, P.honey.copy(.5f), CircleShape)), Alignment.Center) {
            Icon(if (on) I.Check else icon, null, Modifier.size(18.dp), if (on) Color(0xff3A2903) else P.honey)
        }
        Column(Modifier.weight(1f)) {
            Txt(title, 15, Color.White, true, tall = 1.4f)
            if (line.isNotEmpty()) Txt(line, 12, Color.White.copy(.82f), tall = 1.45f)
        }
    }
}

/** صورة وكلام: فوق بعضهما على الهاتف، ومتجاوران على العريض. ما ضاق عنه المكان يُمرَّر. */
@Composable
private fun Stage(look: @Composable (Dp) -> Unit, words: @Composable ColumnScope.(short: Boolean) -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing).padding(bottom = BAR)) {
        val w = maxWidth
        val h = maxHeight
        if (w >= 540.dp && w > h * 1.12f) Row(Modifier.fillMaxSize().padding(horizontal = 30.dp), Arrangement.spacedBy(26.dp), Alignment.CenterVertically) {
            Box(Modifier.weight(.42f), Alignment.Center) { look(minOf(w * .30f, h * .60f, 260.dp)) }
            Column(Modifier.weight(.58f).verticalScroll(rememberScrollState()).heightIn(min = h), Arrangement.spacedBy(if (h < 330.dp) 8.dp else 12.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) { words(h < 330.dp) }
        } else Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).heightIn(min = h).padding(horizontal = 28.dp), Arrangement.spacedBy(if (h < 480.dp) 14.dp else 26.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
            look(minOf(w * .50f, h * (if (h < 480.dp) .21f else .29f), 240.dp))
            Column(Modifier.widthIn(max = 460.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) { words(h < 480.dp) }
        }
    }
}

@Composable
private fun InitiativePage() {
    val motion = ValueAnimator.areAnimatorsEnabled()
    Stage({ side -> OfficialMark(side * 1.5f, motion) }) { short ->
        Head("نقرأ الكتاب معًا", if (short) 25 else 29, P.honey, Modifier.semantics { heading() }, center = true, tall = 1.45f)
        Txt("«وقتي ثمين» مبادرة قراءة من جمعية الارتقاء الخيرية في إربد، بدأت عام ٢٠٢٠. نختار كتابًا، ونقسّمه أورادًا على أيام، فيختمه القرّاء معًا.", 16, Color.White.copy(.93f), center = true, tall = 1.85f)
        Spacer(Modifier.height(2.dp))
        Row(fill, Arrangement.SpaceEvenly) {
            Step(I.AutoStories, "كتاب واحد")
            Step(I.EventAvailable, "وِرد كل يوم")
            Step(I.Users, "نختمه معًا")
        }
        if (!short) Txt("قرأت المبادرة أكثر من ٥٠ كتابًا", 14, P.honey, true, center = true)
    }
}

@Composable
private fun RowScope.Step(icon: ImageVector, title: String) = Column(Modifier.weight(1f).semantics(true) {}, Arrangement.spacedBy(7.dp), Alignment.CenterHorizontally) {
    Box(Modifier.size(50.dp).background(P.night.copy(.42f), CircleShape).border(1.2.dp, P.honey.copy(.55f), CircleShape), Alignment.Center) { Icon(icon, null, Modifier.size(23.dp), P.honey) }
    Txt(title, 14, Color.White, true, center = true, lines = 2, tall = 1.4f)
}

/** صورة قاعتها تذوب في السماء، ثم الشعار وما هي وأين هي. */
@Composable
private fun PlacePage() {
    val p = rememberPlace()
    val near = remember { Animatable(1f) }
    LaunchedEffect(Unit) { if (ValueAnimator.areAnimatorsEnabled()) near.animateTo(1.07f, tween(9000, easing = LinearOutSlowInEasing)) }
    BoxWithConstraints(Modifier.fillMaxSize().clipToBounds()) {
        val high = maxHeight
        val short = high < 640.dp
        val wide = maxWidth >= 540.dp && maxWidth > high * 1.12f
        val melt = if (wide) Brush.horizontalGradient(0f to Color.Black, .62f to Color.Black, 1f to Color.Transparent) else Brush.verticalGradient(0f to Color.Black, .55f to Color.Black, 1f to Color.Transparent)
        Photo(
            "hall", (if (wide) Modifier.align(AbsoluteAlignment.CenterLeft).fillMaxHeight().fillMaxWidth(.52f) else Modifier.align(Alignment.TopCenter).fillMaxWidth().fillMaxHeight(if (short) .40f else .47f))
                .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent { drawContent(); drawRect(melt, blendMode = BlendMode.DstIn) }.clipToBounds().graphicsLayer { scaleX = near.value; scaleY = near.value }
        )
        // «تخطَّ» وساعة الهاتف فوق الصورة: ظلّ خفيف في أعلاها يبيّنهما
        Box(Modifier.align(Alignment.TopCenter).fillMaxWidth().height(130.dp).background(Brush.verticalGradient(listOf(P.night.copy(.74f), Color.Transparent))))
        Box((if (wide) Modifier.align(AbsoluteAlignment.CenterRight).fillMaxHeight().fillMaxWidth(.50f) else Modifier.fillMaxSize()).windowInsetsPadding(WindowInsets.safeDrawing).padding(bottom = BAR)) {
            val top = if (wide) 0.dp else high * (if (short) .28f else .37f)
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(top = top).padding(horizontal = if (wide) 18.dp else 28.dp),
                Arrangement.spacedBy(13.dp, Alignment.CenterVertically), Alignment.CenterHorizontally
            ) {
                RakwaLogo(if (short) 36.dp else 44.dp, bright = true)
                Txt("مقهى ومكتبة في إربد، منها انطلقت المبادرة. آلاف العناوين على رفوفها، وجلسات هادئة للقراءة والدراسة، ومعها القهوة.", 16, Color.White.copy(.93f), mod = Modifier.widthIn(max = 460.dp), center = true, tall = 1.85f)
                if (p != null) Column(Modifier.widthIn(max = 460.dp).fillMaxWidth().background(P.night.copy(.44f), round).padding(horizontal = 16.dp, vertical = 12.dp), Arrangement.spacedBy(9.dp)) {
                    Told(I.MapPin, p.place)
                    Told(I.Schedule, rememberDoor(p).text)
                }
                if (!short || wide) Txt("صورها ومواعيدها وموقعها في صفحتها داخل التطبيق", 13, P.honey, center = true)
            }
        }
    }
}

@Composable
private fun Told(icon: ImageVector, text: String) = Row(fill, Arrangement.spacedBy(11.dp), Alignment.CenterVertically) {
    Icon(icon, null, Modifier.size(20.dp), P.honey)
    Txt(text, 14, Color.White, mod = Modifier.weight(1f), tall = 1.55f)
}
