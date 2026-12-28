package app.waqti.thameen

import android.content.Context
import android.hardware.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.interaction.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.*
import androidx.compose.foundation.text.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.input.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import kotlin.math.*

/** لونا الشعار: الفيروزي بعمقه، والذهبي بدرجاته، على أبيض صافٍ. */
object P {
    var dark by mutableStateOf(false)
    val teal = Color(0xff0B5C65)
    val aqua = Color(0xff1F8791)
    val gold = Color(0xffD9AE45)
    val honey = Color(0xffF3DDA0)
    val night = Color(0xff04343B)
    val deep = Color(0xff0A4E56)
    val bg get() = if (dark) Color(0xff071A1E) else Color(0xffFFFFFF)
    val card get() = if (dark) Color(0xff0E282D) else Color(0xffF4F8F8)
    val soft get() = if (dark) Color(0xff15363C) else Color(0xffE8F1F1)
    val cream get() = if (dark) Color(0xff1B2E2C) else Color(0xffFBF6E9)
    val line get() = if (dark) Color(0xff1C3D43) else Color(0xffE6EDEC)
    val ink get() = if (dark) Color(0xffECF4F2) else Color(0xff0A2327)
    val muted get() = if (dark) Color(0xff9DB4B5) else Color(0xff5F7477)
    val link get() = if (dark) Color(0xff79CFD6) else teal
    val amber get() = if (dark) honey else Color(0xff8A6112)
}

val goldLeaf = Brush.linearGradient(listOf(Color(0xffF7E2A6), Color(0xffDDB152), Color(0xffC6963A)))

val Plex = FontFamily(Font(R.font.plex), Font(R.font.plexbold, FontWeight.Bold))
/** العناوين: خط المملكة من مجمع الملك فهد. */
val Ksa = FontFamily(Font(R.font.kingdom))
val KsaX = FontFamily(Font(R.font.kingdomx))
/** نص الكتاب: نسخ عثمان طه. */
val Taha = FontFamily(Font(R.font.taha), Font(R.font.tahabold, FontWeight.Bold))
/** آيات المصحف وحدها: خط حفص من مجمع الملك فهد. رسم المصحف وعلاماته لا يصح في غيره. */
val Hafs = FontFamily(Font(R.font.hafs))

@OptIn(ExperimentalTextApi::class)
val Naskh = FontFamily(
    Font(R.font.naskh, FontWeight.Normal, variationSettings = FontVariation.Settings(FontVariation.weight(450))),
    Font(R.font.naskh, FontWeight.Bold, variationSettings = FontVariation.Settings(FontVariation.weight(700)))
)
val Scheherazade = FontFamily(Font(R.font.scheherazade))
val fill = Modifier.fillMaxWidth()
val round = RoundedCornerShape(22.dp)

data class Screen(val name: String, val book: Book? = null, val arg: Int = -1, val text: String = "") {
    val key = name + (book?.id ?: "") + arg + text
}

@Stable
class Nav {
    /** ٠ اليوم، ١ المكتبة، ٢ اسأل، ٣ حسابي. والساعة في الوسط باب لا تبويب. */
    var tab by mutableIntStateOf(0)
    val stack = mutableStateListOf<Screen>()
    var sheet by mutableStateOf<Screen?>(null)
    /** صفحات جاوز التمرير ترويستها، فيُلوَّن شريط الحالة. */
    val strips = mutableStateMapOf<String, Boolean>()
    val top get() = stack.lastOrNull()
    fun open(name: String, book: Book? = null, arg: Int = -1, text: String = "") {
        sheet = null
        stack.add(Screen(name, book, arg, text))
    }
    fun ask(name: String, book: Book? = null, arg: Int = -1, text: String = "") { sheet = Screen(name, book, arg, text) }
    fun back() { if (sheet != null) sheet = null else if (stack.isNotEmpty()) stack.removeAt(stack.lastIndex) }
    fun go(i: Int) { tab = i; stack.clear(); sheet = null }
    /** إلى القارئ. الصفحة تبدأ من صفر، و[find] نص يُعلَّم عند الوصول. */
    fun read(b: Book, page: Int = -1, find: String = "") = open("reader", b, page, find)
}

val LocalNav = staticCompositionLocalOf<Nav> { error("nav") }
val LocalStore = staticCompositionLocalOf<Library> { error("store") }
val LocalHere = staticCompositionLocalOf { "" }
val nav: Nav @Composable get() = LocalNav.current
val lib: Library @Composable get() = LocalStore.current

/** «رضي الله عنه» و«رحمه الله» وأخواتها حرف واحد لا يرسمه خط الكتاب: تُرسم بخط النسخ، فلا تسقط من النص. */
private val prayers = Regex("[\\uFD40-\\uFD4F\\uFDCF\\uFDFB\\uFDFD-\\uFDFF]+")
fun withPrayers(text: String) = buildAnnotatedString { append(text); prayers.findAll(text).forEach { addStyle(SpanStyle(fontFamily = Naskh), it.range.first, it.range.last + 1) } }

@Composable
fun Txt(
    text: String, size: Int = 15, color: Color = P.ink, bold: Boolean = false, mod: Modifier = Modifier,
    lines: Int = Int.MAX_VALUE, center: Boolean = false, font: FontFamily = Plex, tall: Float = 1.6f
) {
    Text(
        withPrayers(text), mod, color = color, fontSize = size.sp, lineHeight = (size * tall).sp, fontFamily = font,
        fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal, maxLines = lines,
        overflow = TextOverflow.Ellipsis, textAlign = if (center) TextAlign.Center else TextAlign.Start
    )
}

/** نص من كتاب في أسطر محدودة. إن طال انتهى بكلمة تامة: لا تنقطع كلمة من آية أو حديث في وسطها. */
@Composable
fun Excerpt(text: String, size: Int, lines: Int, tall: Float) {
    var shown by remember(text, size, lines) { mutableStateOf(text) }
    Text(
        withPrayers(shown), color = P.ink, fontSize = size.sp, lineHeight = (size * tall).sp, fontFamily = Taha, maxLines = lines, overflow = TextOverflow.Clip,
        onTextLayout = { l ->
            if (l.hasVisualOverflow) {
                val seen = shown.take(l.getLineEnd(minOf(lines, l.lineCount) - 1, true)).trimEnd(' ', '\u00A0', '…')
                if (' ' in seen) shown = seen.substringBeforeLast(' ').trimEnd(' ', '،', ':', '؛') + "\u00A0…"
            }
        }
    )
}

/** عنوان بخط المملكة. */
@Composable
fun Head(text: String, size: Int = 19, color: Color = P.ink, mod: Modifier = Modifier, lines: Int = Int.MAX_VALUE, center: Boolean = false, tall: Float = 1.45f) =
    Txt(text, size, color, false, mod, lines, center, Ksa, tall)

/** ضغطة لها ثقل: ينكمش العنصر قليلًا ثم يعود. */
fun Modifier.press(enabled: Boolean = true, long: (() -> Unit)? = null, act: () -> Unit) = composed {
    val source = remember { MutableInteractionSource() }
    val down by source.collectIsPressedAsState()
    val s = animateFloatAsState(if (down) .97f else 1f, spring(dampingRatio = .6f, stiffness = 800f), label = "press")
    val touch = LocalHapticFeedback.current
    graphicsLayer { scaleX = s.value; scaleY = s.value }.combinedClick(source, enabled, long?.let { { touch.performHapticFeedback(HapticFeedbackType.LongPress); it() } }, act)
}

@OptIn(ExperimentalFoundationApi::class)
private fun Modifier.combinedClick(source: MutableInteractionSource, enabled: Boolean, long: (() -> Unit)?, act: () -> Unit) =
    combinedClickable(source, null, enabled, role = Role.Button, onLongClick = long, onClick = act)

@Composable
fun Round(icon: ImageVector, title: String, tint: Color = P.link, back: Color = P.soft, size: Int = 42, act: () -> Unit) {
    Box(Modifier.size(size.dp).press(act = act).background(back, CircleShape).semantics { contentDescription = title }, Alignment.Center) {
        Icon(icon, null, Modifier.size(if (size < 42) 18.dp else 21.dp), tint)
    }
}

/** زر رئيسي. ٠ فيروزي، ١ هادئ، ٢ ذهبي. */
@Composable
fun Big(title: String, icon: ImageVector? = null, mod: Modifier = fill, kind: Int = 0, enabled: Boolean = true, act: () -> Unit) {
    val fore = when (kind) { 0 -> Color.White; 1 -> P.link; else -> Color(0xff3A2903) }
    val paint = when (kind) { 0 -> SolidColor(P.teal); 1 -> SolidColor(P.soft); else -> goldLeaf }
    Row(
        mod.heightIn(min = 50.dp).alpha(if (enabled) 1f else .42f).press(enabled, act = act).background(paint, CircleShape).padding(horizontal = 18.dp, vertical = 9.dp),
        Arrangement.Center, Alignment.CenterVertically
    ) {
        if (icon != null) { Icon(icon, null, Modifier.size(20.dp), fore); Spacer(Modifier.width(9.dp)) }
        Txt(title, 15, fore, true, center = true, tall = 1.45f)
    }
}

@Composable
fun Tile(mod: Modifier = fill, color: Color = P.card, pad: Int = 18, gap: Int = 10, act: (() -> Unit)? = null, block: @Composable ColumnScope.() -> Unit) {
    Column(
        mod.then(if (act != null) Modifier.press(act = act) else Modifier).clip(round).background(color).padding(pad.dp),
        Arrangement.spacedBy(gap.dp), content = block
    )
}

@Composable
fun Section(title: String, more: String = "", act: () -> Unit = {}) {
    Row(fill.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Head(title, 19, mod = Modifier.weight(1f).semantics { heading() })
        if (more.isNotBlank()) Txt(more, 13, P.amber, true, Modifier.press(act = act).padding(vertical = 8.dp, horizontal = 4.dp))
    }
}

// ---------------------------------------------------------------- الترويسة: مينا فيروزية محفورة يدور فيها الضوء
private object Enamel {
    private val lit = Color(0xff78D6DC)
    private val dim = Color(0xff011E24)
    private val stops = arrayOf(
        0f to lit.copy(.40f), .06f to lit.copy(.16f), .14f to dim.copy(.22f), .22f to dim.copy(.46f), .30f to dim.copy(.30f), .40f to lit.copy(.08f), .50f to lit.copy(.34f),
        .57f to lit.copy(.12f), .66f to dim.copy(.28f), .75f to dim.copy(.50f), .86f to dim.copy(.26f), .94f to lit.copy(.14f), 1f to lit.copy(.40f)
    )
    fun sweep(c: Offset) = Brush.sweepGradient(*stops, center = c)

    /** لولبان متقاطعان يضيقان نحو المركز، كنقش قبّة. */
    private val kept = object : LinkedHashMap<List<Float>, ImageBitmap>(16, .75f, true) { override fun removeEldestEntry(e: MutableMap.MutableEntry<List<Float>, ImageBitmap>) = values.sumOf { it.width * it.height } > 5_000_000 }
    fun web(w: Float, h: Float, c: Offset, inner: Float, far: Float, count: Int, density: Float): ImageBitmap = kept.getOrPut(listOf(w, h, c.x, c.y, inner, count.toFloat())) { carve(w, h, c, inner, far, count, density) }
    private fun carve(w: Float, h: Float, c: Offset, inner: Float, far: Float, count: Int, density: Float): ImageBitmap {
        val k = .8f
        val b = android.graphics.Bitmap.createBitmap((w * k).toInt().coerceAtLeast(1), (h * k).toInt().coerceAtLeast(1), android.graphics.Bitmap.Config.ARGB_8888)
        val v = android.graphics.Canvas(b).apply { scale(k, k) }
        val pen = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
            style = android.graphics.Paint.Style.STROKE; strokeWidth = .8f * density
            shader = android.graphics.RadialGradient(c.x, c.y, far, intArrayOf(0x00FFE8AA, 0x2CFFE8AA, 0x1CE6FAFA, 0x0AE6FAFA), (inner / far).coerceIn(0f, .3f).let { floatArrayOf(it * 1.12f, (it * 2.3f).coerceAtMost(.42f), .55f, 1f) }, android.graphics.Shader.TileMode.CLAMP)
        }
        val grow = ln(far / inner)
        for (dir in listOf(1f, -1f)) for (i in 0 until count) {
            val from = i / count.toFloat() * 2 * PI.toFloat()
            val p = android.graphics.Path()
            for (j in 0..72) { val u = j / 72f; val r = inner * exp(grow * u); val a = from + dir * 1.05f * grow * u; val x = c.x + r * cos(a); val y = c.y + r * sin(a); if (j == 0) p.moveTo(x, y) else p.lineTo(x, y) }
            v.drawPath(p, pen)
        }
        return b.asImageBitmap()
    }
}

/** [x] نسبة من اليسار، و[y] من أعلى العنصر: مركز الضوء والنقش. */
fun Modifier.dial(x: Float, y: Dp, shade: Float = .55f, inner: Dp = 22.dp, count: Int = 36, light: () -> Float = { 0f }) = clipToBounds().drawWithCache {
    val c = Offset(size.width * x, y.toPx())
    val far = hypot(maxOf(abs(c.x), abs(size.width - c.x)), maxOf(abs(c.y), abs(size.height - c.y))) + 8.dp.toPx()
    val base = Brush.verticalGradient(listOf(Color(0xff0A555E), Color(0xff0B5C65)))
    val sweep = Enamel.sweep(c)
    val web = Enamel.web(size.width, size.height, c, inner.toPx(), far, count, density)
    val veil = Brush.horizontalGradient(.35f to Color.Transparent, 1f to Color(0xff053E46).copy(shade))
    val box = IntSize(size.width.roundToInt(), size.height.roundToInt())
    onDrawBehind {
        drawRect(base)
        rotate(-28.6f + light(), c) { drawCircle(sweep, far, c) }
        drawImage(web, dstSize = box, filterQuality = FilterQuality.Low)
        if (shade > 0f) drawRect(veil)
    }
}

/** ميل الهاتف بالدرجات، ناعمًا. به يتحرك الضوء على المينا كما يتحرك على مينا ساعة حقيقية. */
@Composable
fun tiltLight(): State<Float> {
    val ctx = LocalContext.current
    val v = remember { mutableFloatStateOf(0f) }
    DisposableEffect(Unit) {
        val m = ctx.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        var now = 0f
        val l = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                now += ((e.values[0] / 9.81f).coerceIn(-1f, 1f) * 46f - now) * .10f
                if (abs(now - v.floatValue) > .35f) v.floatValue = now
            }
            override fun onAccuracyChanged(a: Sensor?, b: Int) {}
        }
        m?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let { m.registerListener(l, it, SensorManager.SENSOR_DELAY_UI) }
        onDispose { m?.unregisterListener(l) }
    }
    return v
}

@Composable
fun Strip(past: () -> Boolean) {
    val n = nav
    val key = LocalHere.current
    LaunchedEffect(key) { snapshotFlow(past).collect { n.strips[key] = it } }
}
@Composable fun Strip(list: LazyListState) { val far = with(LocalDensity.current) { 90.dp.roundToPx() }; Strip { list.firstVisibleItemIndex > 0 || list.firstVisibleItemScrollOffset > far } }

/** ترويسة الصفحات، وتحتها حافة الورقة البيضاء المستديرة. */
@Composable
fun Crown(
    title: String, line: String = "", back: Boolean = true, extra: (@Composable RowScope.() -> Unit)? = null, x: Float = -.05f, y: Dp = (-14).dp,
    float: (@Composable () -> Unit)? = null, body: (@Composable ColumnScope.() -> Unit)? = null
) {
    val n = nav
    Box(fill) {
        val sky = lib.sky
        Column(fill.clockHorizon(sky, .84f, if(x > 0f) x else .26f, y <= 0.dp, if (y > 0.dp) Rect(0f,.46f,1f,1f) else allWords, if (y > 0.dp) Offset(.14f,.31f) else null)
            .drawWithCache {
                val c = Offset(size.width*x,y.toPx())
                val r = maxOf(size.width, size.height)*.63f
                val tint = Brush.verticalGradient(listOf(Color.Transparent,skies[sky].top.copy(.34f)))
                val gold = skies[sky].light
                onDrawBehind {
                    if (x < 0f) for(i in 1..6) drawCircle(gold.copy(.085f),r*i/7f,c,style=androidx.compose.ui.graphics.drawscope.Stroke(.7.dp.toPx()))
                    drawRect(tint)
                }
            }.statusBarsPadding().padding(horizontal = 20.dp).padding(top = if (back) 8.dp else 16.dp, bottom = if (float != null) 74.dp else 46.dp)) {
            Row(fill.heightIn(min = 46.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                if (back) Round(I.ArrowForward, "رجوع", Color.White, Color.White.copy(.13f)) { n.back() }
                if (title.isNotBlank()) Head(title, if (back) 21 else 29, Color.White, Modifier.weight(1f).semantics { heading() }, if (back) 1 else 2, tall = 1.4f) else Spacer(Modifier.weight(1f))
                extra?.invoke(this)
            }
            if (line.isNotBlank()) Txt(line, 14, Color.White.copy(.84f), mod = Modifier.padding(top = 2.dp))
            body?.invoke(this)
        }
        Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(29.dp).background(P.bg, RoundedCornerShape(topStart = 29.dp, topEnd = 29.dp)))
        if (float != null) Box(Modifier.align(Alignment.BottomCenter).padding(horizontal = 20.dp)) { float() }
    }
}

/** صفحة كاملة: ترويسة ثم محتوى يُمرَّر. */
@Composable
fun Page(title: String, back: Boolean = true, extra: (@Composable RowScope.() -> Unit)? = null, gap: Int = 14, line: String = "", head: (@Composable ColumnScope.() -> Unit)? = null, block: @Composable ColumnScope.() -> Unit) {
    val scroll = rememberScrollState()
    val far = with(LocalDensity.current) { 90.dp.roundToPx() }
    Strip { scroll.value > far }
    Column(Modifier.fillMaxSize().background(P.bg).verticalScroll(scroll)) {
        Crown(title, line, back, extra, body = head)
        Column(fill.padding(horizontal = 20.dp), Arrangement.spacedBy(gap.dp)) { block() }
        Spacer(Modifier.navigationBarsPadding().height(if (back) 26.dp else 110.dp))
    }
}

/** خانة السؤال والبحث البيضاء الطافية على الترويسة. */
@Composable
fun AskBar(hint: String, icon: ImageVector = I.ArrowUp, mic: (() -> Unit)? = null, act: () -> Unit) {
    Row(
        fill.height(56.dp).shadow(16.dp, CircleShape, ambientColor = P.night.copy(.5f), spotColor = P.night.copy(.5f)).background(P.bg, CircleShape).then(if (P.dark) Modifier.border(1.dp, P.line, CircleShape) else Modifier).press(act = act).padding(start = 20.dp, end = 8.dp),
        Arrangement.spacedBy(6.dp), Alignment.CenterVertically
    ) {
        Txt(hint, 15, P.muted, lines = 1, mod = Modifier.weight(1f))
        if (mic != null) Round(I.Mic, "اسأل بصوتك", P.link, Color.Transparent, 40, mic)
        Box(Modifier.size(40.dp).background(P.teal, CircleShape), Alignment.Center) { Icon(icon, null, Modifier.size(20.dp), Color.White) }
    }
}

/** الأرقام في الحقول كما هي في التطبيق كله: ١٢٣. */
private val EasternDigits = VisualTransformation { t -> TransformedText(androidx.compose.ui.text.AnnotatedString(ar(t.text)), OffsetMapping.Identity) }

@Composable
fun Field(
    value: String, hint: String, limit: Int = 150, secret: Boolean = false, multi: Boolean = false, keyboard: KeyboardType = KeyboardType.Text,
    icon: ImageVector? = null, mod: Modifier = fill, done: (() -> Unit)? = null, change: (String) -> Unit
) {
    OutlinedTextField(
        value, { change(it.take(limit)) }, mod, shape = if (multi) RoundedCornerShape(22.dp) else CircleShape, singleLine = !multi, minLines = if (multi) 3 else 1,
        textStyle = TextStyle(fontFamily = Plex, fontSize = 16.sp, color = P.ink, textDirection = if (keyboard == KeyboardType.Text) TextDirection.Content else TextDirection.Ltr, textAlign = if (keyboard == KeyboardType.Number) TextAlign.Right else TextAlign.Unspecified),
        placeholder = { Txt(hint, 15, P.muted, lines = 1) }, leadingIcon = icon?.let { { Icon(it, null, Modifier.size(20.dp), tint = P.muted) } },
        trailingIcon = if (icon != null && value.isNotEmpty()) ({ IconButton({ change("") }) { Icon(I.Close, "مسح", Modifier.size(19.dp), tint = P.muted) } }) else null,
        visualTransformation = if (secret) PasswordVisualTransformation() else if (keyboard == KeyboardType.Number) EasternDigits else VisualTransformation.None,
        keyboardOptions = KeyboardOptions(keyboardType = if (secret) KeyboardType.Password else keyboard, imeAction = if (done != null) ImeAction.Search else ImeAction.Default),
        keyboardActions = KeyboardActions(onSearch = { done?.invoke() }),
        colors = OutlinedTextFieldDefaults.colors(
            focusedContainerColor = P.bg, unfocusedContainerColor = P.bg, focusedBorderColor = P.link, unfocusedBorderColor = P.line, cursorColor = P.link
        )
    )
}

@Composable
fun Chips(labels: List<String>, current: Int, mod: Modifier = fill, pick: (Int) -> Unit) {
    LazyRow(mod, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        itemsIndexed(labels) { i, title -> Chip(title, i == current) { pick(i) } }
    }
}

/** اختيار بين صفحات قليلة متساوية، في شريط واحد. */
@Composable
fun Tabs(labels: List<String>, current: Int, pick: (Int) -> Unit) {
    Row(fill.background(P.soft, CircleShape).padding(4.dp), Arrangement.spacedBy(3.dp)) {
        labels.forEachIndexed { i, label ->
            val back by animateColorAsState2(if (i == current) P.teal else Color.Transparent)
            Box(Modifier.weight(1f).heightIn(min = 42.dp).press { pick(i) }.background(back, CircleShape).semantics { selected = i == current }.padding(vertical = 6.dp), Alignment.Center) {
                Txt(label, 14, if (i == current) Color.White else P.muted, i == current, lines = 1)
            }
        }
    }
}

/** أسطر متصلة في بطاقة واحدة، والسطر الأخير بلا شعرة تحته. */
@Composable
fun Group(block: @Composable ColumnScope.() -> Unit) = Column(fill.clip(RoundedCornerShape(24.dp)).background(P.card).padding(horizontal = 16.dp, vertical = 4.dp), content = block)

@Composable
fun Chip(title: String, on: Boolean, icon: ImageVector? = null, act: () -> Unit) {
    val back by animateColorAsState2(if (on) P.teal else P.bg)
    val edge by animateColorAsState2(if (on) P.teal else P.line)
    Row(Modifier.press(act = act).background(back, CircleShape).border(1.dp, edge, CircleShape).padding(horizontal = 15.dp, vertical = 7.dp).semantics { selected = on }, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        if (icon != null) Icon(icon, null, Modifier.size(16.dp), if (on) Color.White else P.link)
        Txt(title, 13, if (on) Color.White else P.ink.copy(.86f), on, lines = 1, tall = 1.6f)
    }
}

@Composable
fun animateColorAsState2(c: Color) = androidx.compose.animation.animateColorAsState(c, tween(220), label = "color")

@Composable
fun Meter(part: Float, color: Color = P.gold, track: Color = P.soft, height: Int = 4) {
    val v by animateFloatAsState(part.coerceIn(0f, 1f), tween(900, easing = FastOutSlowInEasing), label = "meter")
    Canvas(fill.height(height.dp)) {
        val r = CornerRadius(size.height / 2)
        drawRoundRect(track, cornerRadius = r)
        if (v > 0f) {
            val w = (size.width * v).coerceAtLeast(size.height)
            val at = Offset(if (layoutDirection == LayoutDirection.Rtl) size.width - w else 0f, 0f)
            if (color == P.gold) drawRoundRect(Brush.horizontalGradient(listOf(Color(0xffC6963A), Color(0xffE9C970)), at.x, at.x + w), at, Size(w, size.height), r) else drawRoundRect(color, at, Size(w, size.height), r)
        }
    }
}

/** رقم يعدّ صعودًا حتى يستقر. */
@Composable
fun counting(to: Int, ms: Int = 1100): Int {
    val v = remember { Animatable(0f) }
    LaunchedEffect(to) { v.animateTo(to.toFloat(), tween(ms, easing = FastOutSlowInEasing)) }
    return v.value.toInt()
}

@Composable
fun Fact(value: String, label: String, mod: Modifier = Modifier, color: Color = P.ink, quiet: Color = P.muted) {
    Column(mod, horizontalAlignment = Alignment.CenterHorizontally) {
        Head(value, 20, color, lines = 1, tall = 1.4f)
        Txt(label, 12, quiet, lines = 1, center = true)
    }
}

/** حقائق في صف واحد يفصل بينها خط شعرة. */
@Composable
fun Facts(vararg list: Pair<String, String>, color: Color = P.ink) {
    Row(fill.height(IntrinsicSize.Min), verticalAlignment = Alignment.CenterVertically) {
        list.forEachIndexed { i, (v, l) ->
            if (i > 0) Box(Modifier.width(1.dp).fillMaxHeight(.62f).background(P.line))
            Fact(v, l, Modifier.weight(1f), color)
        }
    }
}

/** الساعة على أرض فاتحة: في علبة من مينا فيروزي لها إطار ذهبي، كما تُعرض الساعة الثمينة. */
@Composable
fun Cased(w: Int, h: Int, corner: Int = 26, glass: @Composable () -> Unit) {
    val shape = RoundedCornerShape(corner.dp)
    Box(Modifier.size(w.dp, h.dp).clip(shape).dial(.5f, (h * .5f).dp, 0f, (h * .09f).dp, 30).border(1.5.dp, goldLeaf, shape), Alignment.Center) { glass() }
}

@Composable
fun Wait(title: String) {
    var long by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { kotlinx.coroutines.delay(8000); long = true }
    Column(fill.padding(vertical = 30.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
        Cased(80, 80, 40) { TurningGlass(Modifier.size(38.dp, 60.dp)) }
        Txt(title, 14, P.muted)
        if (long) Txt("الاتصال بطيء، ما زلنا نحاول", 13, P.muted.copy(.8f))
    }
}

@Composable
fun Oops(text: String, again: () -> Unit) {
    KeepTrying(text == message(java.io.IOException()), again)
    Tile {
        Txt(text, 15)
        Big("أعد المحاولة", I.Refresh, kind = 1, act = again)
    }
}

@Composable fun Hair() = Box(fill.height(1.dp).background(P.line))

// ---------------------------------------------------------------- الكتب: قماش مشدود وإطار مذهّب ونجمة ثمانية
class Cloth(val a: Color, val b: Color, val ink: Color, val gilt: Boolean)
private val cloths = listOf(
    Cloth(Color(0xff0E6871), Color(0xff0A4E56), Color(0xffEBCB80), true), Cloth(Color(0xff0B4149), Color(0xff062B31), Color(0xffE6C678), true),
    Cloth(Color(0xffFBF5E4), Color(0xffEFE3C6), Color(0xff8A6314), false), Cloth(Color(0xffC2933A), Color(0xff97691A), Color(0xffFFF4D6), false), Cloth(Color(0xffD6E8E8), Color(0xffBCD6D7), Color(0xff0A4E56), false)
)
private val turnOf = intArrayOf(0, 1, 2, 0, 4, 1, 3, 2)
fun clothOf(b: Book): Cloth = if (b.club) cloths[0] else if (b.local || b.own) cloths[4] else cloths[turnOf[b.id.hashCode().absoluteValue % 8]]
fun leather(b: Book) = clothOf(b).a

/** العنوان بلا ذكر الطبعة والمحقق، للأغلفة والأسطر الضيقة. */
val Book.short get() = title.substringBefore(" - ").substringBefore(" = ").trim()

fun star8(c: Offset, r: Float) = Path().apply { for (i in 0 until 16) { val a = i * PI.toFloat() / 8 - PI.toFloat() / 2; val q = if (i % 2 == 1) r * .765f else r; val x = c.x + q * cos(a); val y = c.y + q * sin(a); if (i == 0) moveTo(x, y) else lineTo(x, y) }; close() }

@Composable
fun Binding(b: Book, mod: Modifier) {
    val k = clothOf(b)
    BoxWithConstraints(mod.aspectRatio(.685f)) {
        val w = maxWidth.value
        val shape = RoundedCornerShape(topStart = (w * .03f).dp, bottomStart = (w * .03f).dp, topEnd = (w * .015f).dp, bottomEnd = (w * .015f).dp)
        Box(Modifier.fillMaxSize().shadow((w * .075f).coerceIn(2f, 14f).dp, shape, ambientColor = Color(0xff06282E), spotColor = Color(0xff06282E)).clip(shape).drawWithCache {
            val sw = size.width; val sh = size.height
            val big = w >= 58
            val ground = Brush.linearGradient(listOf(k.a, k.b), Offset.Zero, Offset(sw, sh))
            // الكعب إلى اليمين، وضوء خفيف من أعلى اليسار
            val spine = Brush.horizontalGradient(0f to Color.White.copy(.10f), .5f to Color.Transparent, .90f to Color.Transparent, .925f to Color.Black.copy(.22f), .94f to Color.White.copy(.14f), 1f to Color.Black.copy(.16f))
            val ink: Brush = if (k.gilt) Brush.linearGradient(listOf(Color(0xffFFF0C4), Color(0xffE2BC62), Color(0xffFBE7AE), Color(0xffC2923A)), Offset.Zero, Offset(sw, sh)) else SolidColor(k.ink)
            val m = sw * .085f
            val x0 = m; val y0 = m; val x1 = sw - sw * .145f; val y1 = sh - m
            val e = sw * .030f
            val c = Offset((x0 + x1) / 2, sh * .262f)
            val corner = Path().apply {
                val q = sw * .155f
                listOf(Offset(x0 + e, y0 + e) to Offset(1f, 1f), Offset(x1 - e, y0 + e) to Offset(-1f, 1f), Offset(x0 + e, y1 - e) to Offset(1f, -1f), Offset(x1 - e, y1 - e) to Offset(-1f, -1f)).forEach { (o, s) ->
                    fun x(v: Float) = o.x + s.x * q * v
                    fun y(v: Float) = o.y + s.y * q * v
                    moveTo(x(0f), y(0f)); lineTo(x(1f), y(0f)); quadraticTo(x(.62f), y(.10f), x(.52f), y(.30f)); quadraticTo(x(.50f), y(.50f), x(.30f), y(.52f)); quadraticTo(x(.10f), y(.62f), x(0f), y(1f)); close()
                }
            }
            val outer = star8(c, sw * .098f); val inner = star8(c, sw * .061f)
            onDrawBehind {
                drawRect(ground); drawRect(Grain.weave); drawRect(spine)
                drawRect(ink, Offset(x0, y0), Size(x1 - x0, y1 - y0), style = Stroke((sw * .0095f).coerceAtLeast(.8f)))
                if (big) {
                    drawRect(ink, Offset(x0 + e, y0 + e), Size(x1 - x0 - 2 * e, y1 - y0 - 2 * e), style = Stroke((sw * .0045f).coerceAtLeast(.6f)))
                    drawPath(corner, if (k.gilt) SolidColor(Color(0xffD6AC50).copy(.82f)) else SolidColor(k.ink.copy(.78f)))
                }
                drawPath(outer, ink, style = Stroke((sw * .010f).coerceAtLeast(.8f))); drawPath(inner, ink)
            }
        })
        val scale = LocalDensity.current.fontScale
        val name = b.short
        val size = if (name.length > 40) w * .086f else if (name.length > 24) w * .100f else if (name.length > 14) w * .118f else w * .138f
        Box(Modifier.fillMaxSize().padding(start = (w * .20f).dp, end = (w * .135f).dp, top = (w * .50f).dp, bottom = (w * .24f).dp), Alignment.Center) {
            Text(name, color = k.ink, fontFamily = KsaX, fontSize = size.sp / scale, lineHeight = (size * 1.42f).sp / scale, textAlign = TextAlign.Center, maxLines = if (w >= 58) 4 else 3, overflow = TextOverflow.Ellipsis)
        }
        if (w >= 76) Text(
            b.author, Modifier.align(Alignment.BottomCenter).padding(start = (w * .22f).dp, end = (w * .155f).dp, bottom = (w * .165f).dp), color = k.ink.copy(.92f), fontFamily = Plex, fontSize = (w * .064f).sp / scale,
            lineHeight = (w * .09f).sp / scale, textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis
        )
    }
}

/** صف أغلفة يُسحب. */
@Composable
fun ShelfRow(books: List<Book>, width: Dp = 92.dp, edge: Dp = 20.dp, act: (Book) -> Unit) {
    val s = lib
    LazyRow(fill, contentPadding = PaddingValues(horizontal = edge), horizontalArrangement = Arrangement.spacedBy(15.dp)) {
        items(books, key = { it.id }) { b ->
            Column(Modifier.width(width).press { act(b) }.semantics(true) { contentDescription = b.title + "، " + b.author }, Arrangement.spacedBy(7.dp)) {
                Binding(b, Modifier.fillMaxWidth().padding(bottom = 6.dp))
                if (s.done(b)) Txt("ختمته", 12, P.amber, true, tall = 1.2f) else if (s.progress(b) > 0f) Meter(s.progress(b), height = 3)
            }
        }
    }
}

@Composable
fun BookLine(b: Book, note: String = "", topic: Boolean = true, act: (() -> Unit)? = null) {
    val n = nav
    val s = lib
    Column(fill.press { act?.invoke() ?: n.open("book", b) }) {
        Row(fill.padding(vertical = 11.dp), Arrangement.spacedBy(15.dp), Alignment.CenterVertically) {
            Binding(b, Modifier.width(48.dp))
            Column(Modifier.weight(1f), Arrangement.spacedBy(1.dp)) {
                Head(b.title, 16, lines = 2, tall = 1.5f)
                Txt(b.author, 13, P.muted, lines = 1)
                val part = s.progress(b)
                if (note.isNotBlank()) Txt(note, 13, P.amber, lines = 2)
                else if (s.done(b)) Txt("ختمته", 13, P.amber, true)
                else if (part > 0) { Spacer(Modifier.height(5.dp)); Meter(part, height = 3) }
                else Txt(describe(b, topic), 12, P.muted.copy(.85f), lines = 1)
            }
        }
        Hair()
    }
}

/** سطر في قائمة: أيقونة ونص وقيمة وسهم. */
@Composable
fun Line(icon: ImageVector?, title: String, value: String = "", tint: Color = P.link, ink: Color = P.ink, last: Boolean = false, act: () -> Unit) {
    Column(fill.press(act = act)) {
        Row(fill.heightIn(min = 55.dp).padding(vertical = 6.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            if (icon != null) Icon(icon, null, Modifier.size(21.dp), tint)
            Txt(title, 15, ink, mod = Modifier.weight(1f), lines = 2)
            if (value.isNotBlank()) Txt(value, 13, P.muted, lines = 1)
            Icon(I.ChevronLeft, null, Modifier.size(17.dp), P.muted.copy(.6f))
        }
        if (!last) Hair()
    }
}

/** المعدود وحده، حين يُكتب عدده فوقه أو قبله: ٣ أيام، ٦٣ يومًا، ١٠٠ يوم. */
fun unit(n: Int, few: String, many: String, one: String = many) = when (n % 100) { in 3..10 -> few; in 11..99 -> many; else -> one }
fun pagesWord(n: Int) = when { n == 1 -> "صفحة واحدة"; n == 2 -> "صفحتان"; else -> ar(n) + " " + unit(n, "صفحات", "صفحة") }
fun minutesWord(n: Int) = when { n == 1 -> "دقيقة"; n == 2 -> "دقيقتان"; else -> ar(n) + " " + unit(n, "دقائق", "دقيقة") }
/** للعناوين: العدد القريب يُكتب كلمة. */
fun minutesSaid(n: Int) = if (n in 3..10) listOf("ثلاث", "أربع", "خمس", "ستّ", "سبع", "ثماني", "تسع", "عشر")[n - 3] + " دقائق" else minutesWord(n).let { if (n == 1) "دقيقة واحدة" else it }
fun daysWord(n: Int) = when { n == 1 -> "يوم واحد"; n == 2 -> "يومان"; else -> ar(n) + " " + unit(n, "أيام", "يومًا", "يوم") }
/** ١٬٥٤٧. بخط Plex وحده: خط العناوين بلا فاصلة آلاف، فتبدو فيه صفرًا. */
fun many(n: Int) = ar("%,d".format(java.util.Locale.ROOT, n).replace(',', '٬'))
fun grainsWord(n: Int) = when { n == 1 -> "حبّة"; n == 2 -> "حبّتان"; else -> many(n) + " " + unit(n, "حبّات", "حبّة") }
fun booksWord(n: Int) = when { n == 1 -> "كتاب واحد"; n == 2 -> "كتابان"; else -> many(n) + " " + unit(n, "كتب", "كتابًا", "كتاب") }
/** بعد «من» وما يعمل عملها: المثنى بالياء. */
fun String.bent() = replace("صفحتان", "صفحتين").replace("كتابان", "كتابين").replace("فتويان", "فتويين").replace("يومان", "يومين").replace("دقيقتان", "دقيقتين")
/** زمن تقريبي بكلام الناس: «ساعتين ونصف». يأتي بعد «نحو». */
fun roughly(m: Int): String {
    val half = (m + 15) / 30; val h = half / 2; val more = if (half % 2 == 1) " ونصف" else ""
    return when { half < 1 -> "ربع ساعة"; h == 0 -> "نصف ساعة"; h == 1 -> "ساعة$more"; h == 2 -> "ساعتين$more"; else -> ar(h) + " " + unit(h, "ساعات", "ساعة") + more }
}
fun hours(m: Int) = if (m < 60) minutesWord(m) else if (m % 60 == 0) "${ar(m / 60)} س" else "${ar(m / 60)} س ${ar(m % 60)} د"
fun clock(sec: Int) = ar(if (sec >= 3600) "%d:%02d:%02d".format(java.util.Locale.ROOT, sec / 3600, sec / 60 % 60, sec % 60) else "%02d:%02d".format(java.util.Locale.ROOT, sec / 60, sec % 60))
fun describe(b: Book, topic: Boolean = true) = when {
    b.local -> "ملف من جهازك"
    b.own -> if (b.length > 0) "كتاب ورقي، ${pagesWord(b.length)}" else "كتاب ورقي"
    b.club -> "كتاب المبادرة"
    else -> listOfNotNull(if (topic) b.topic.ifBlank { null } else if (b.death > 0) "توفي ${ar(b.death)} هـ" else null, if (b.volumes > 1) "${ar(b.volumes)} أجزاء".takeIf { b.volumes in 3..10 } ?: if (b.volumes == 2) "جزءان" else "${ar(b.volumes)} جزءًا" else if (b.length > 0) pagesWord(b.length) else null).joinToString("، ")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Sheet(title: String, close: () -> Unit, scroll: Boolean = true, block: @Composable ColumnScope.() -> Unit) {
    ModalBottomSheet(
        close, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = P.bg, shape = RoundedCornerShape(topStart = 30.dp, topEnd = 30.dp), scrimColor = Color(0xff042A30).copy(.42f),
        dragHandle = { Box(Modifier.padding(top = 11.dp, bottom = 6.dp).size(40.dp, 4.dp).background(P.line, CircleShape)) }
    ) {
        Column((if (scroll) fill.verticalScroll(rememberScrollState()) else fill).padding(horizontal = 22.dp).navigationBarsPadding().imePadding().padding(bottom = 18.dp), Arrangement.spacedBy(14.dp)) {
            if (title.isNotBlank()) Head(title, 21, mod = Modifier.semantics { heading() })
            block()
        }
    }
}
