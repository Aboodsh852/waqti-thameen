package app.waqti.thameen

import android.content.Context
import android.os.SystemClock
import android.provider.Settings
import androidx.compose.ui.graphics.drawscope.inset
import android.hardware.*
import android.media.*
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.*
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.*
import androidx.lifecycle.compose.LifecycleResumeEffect
import kotlinx.coroutines.*
import kotlin.math.*

/**
 * ساعة القراءة الحرّة، للكتاب الورقي أو أي كتاب خارج التطبيق.
 * يُحفظ وقت البدء على الجهاز، فتبقى الساعة صحيحة لو أُغلق التطبيق أو الشاشة.
 */
@Stable
class Focus(private val ctx: Context, val owner: String = "guest") {
    private val p = ctx.getSharedPreferences("focus",0).let { previous ->
        if (!previous.contains("owner")) previous.edit().putString("owner",owner).apply()
        if (previous.getString("owner",null) == owner) previous else ctx.getSharedPreferences("focus-$owner",0)
    }
    fun erase() { reset(); p.edit().clear().apply() }
    var running by mutableStateOf(p.getBoolean("run", false)); private set
    var begun by mutableStateOf(p.getBoolean("begun", false)); private set
    private var from by mutableLongStateOf(p.getLong("from", 0))
    private var held by mutableLongStateOf(p.getLong("held", 0))
    var target by mutableIntStateOf(p.getInt("target", 25)); private set
    var book by mutableStateOf(p.getString("book", "").orEmpty()); private set
    /** جولات متتابعة بينها استراحة. واحدة تعني جلسة عادية. */
    var rounds by mutableIntStateOf(p.getInt("rounds", 1)); private set
    var done by mutableIntStateOf(p.getInt("done", 0)); private set
    private var rest by mutableLongStateOf(p.getLong("rest", 0))
    // On devices without BOOT_COUNT, reuse elapsedRealtime only within this process.
    private companion object { val process = java.util.UUID.randomUUID().toString() }
    private val boot = Settings.Global.getInt(ctx.contentResolver, Settings.Global.BOOT_COUNT, -1)
    private val sameBoot = if (boot >= 0) p.getInt("boot", -1) == boot else p.getString("process", null) == process
    private var tick = if (sameBoot) p.getLong("tick", -1) else -1
    private var breakTick = if (sameBoot) p.getLong("breakTick", -1) else -1
    /** ما دام الهاتف لم يُطفأ فالعدّ من ساعته الداخلية: لا يغيّره ضبط الوقت ولا إقفال الشاشة ولا إغلاق التطبيق.
     * وإن أُعيد تشغيله لم يبق إلا ساعة الحائط، ويمكن تغييرها، فلا تُحسب بها إلا بقية المدة المحددة، أو ساعة إن كان الوقت مفتوحًا. */
    private fun span() = if (tick >= 0) (SystemClock.elapsedRealtime() - tick).coerceAtLeast(0)
        else (System.currentTimeMillis() - from).coerceIn(0, ((if (target > 0) target else 60) * 60_000L - held).coerceAtLeast(0))
    /** تجاوز ما حُدد له بأكثر من عشر دقائق، أو بلغ المفتوح ساعتين: لعل الساعة نُسيت، فيُسأل القارئ. */
    fun forgotten() = elapsed() > if (target > 0) target * 60 + 600 else 7200
    fun allowed() = if (target > 0) target else 60
    val breakEnd get() = rest
    fun elapsedMillis(): Long = (held + if (running) span() else 0L).coerceIn(0L,21_600_000L)
    fun elapsed() = (elapsedMillis()/1000L).toInt()
    fun breakMillis(): Long {
        if (rest == 0L) return 0L
        return (if (breakTick >= 0) breakTick - SystemClock.elapsedRealtime() else rest - System.currentTimeMillis()).coerceIn(0,300000)
    }
    fun resting() = ((breakMillis()+999L)/1000L).toInt()
    /** كم بقي حتى يُنادى القارئ: تمام المدة أو انقضاء الاستراحة. ولا نداء لوقت مفتوح ولا لساعة متوقفة. */
    fun due(): Long? = if (running) (if (target > 0) target * 60_000L - elapsedMillis() else null) else if (rest > 0) breakMillis() else null
    /** ما زال الوقت يزيد. وبعد إعادة تشغيل الهاتف يقف عند المسموح. */
    fun counting() = running && (tick >= 0 || elapsedMillis() < allowed() * 60_000L)
    fun sandLevel() = sandPosition(elapsedMillis(),target,breakMillis())
    fun untilNextSecond(): Long {
        val remaining = breakMillis()
        return if(remaining > 0) (remaining-1L)%1000L+1L else 1000L-elapsedMillis()%1000L
    }
    private fun keep() = p.edit().putString("process",process).putLong("breakTick", breakTick).putInt("boot",boot).putLong("tick",tick).putBoolean("run", running).putBoolean("begun", begun).putLong("from", from).putLong("held", held).putInt("target", target).putString("book", book).putInt("rounds", rounds).putInt("done", done).putLong("rest", rest).apply()
    fun aim(m: Int) { if (begun) return; target = m.coerceIn(0, 180); if (target == 0) rounds = 1; keep() }
    fun read(b: Book?) { book = b?.id.orEmpty(); keep() }
    fun plan(n: Int) { if (begun) return; rounds = if (target == 0) 1 else n.coerceIn(1, 4); done = 0; keep() }
    fun start() { if (running) return; rest = 0; breakTick = -1; tick = SystemClock.elapsedRealtime(); from = System.currentTimeMillis(); running = true; begun = true; keep(); Bell.focus(ctx, this) }
    fun pause() { if (!running) return; held = elapsedMillis(); running = false; keep(); Bell.quiet(ctx) }
    fun reset() { running = false; begun = false; held = 0; done = 0; rest = 0; breakTick = -1; tick = -1; keep(); Bell.quiet(ctx) }
    /** أنهى جولة: تُحفظ دقائقها وتبدأ استراحة خمس دقائق. */
    fun breathe() { running = false; held = 0; done++; breakTick = SystemClock.elapsedRealtime() + 300_000; rest = System.currentTimeMillis() + 300_000; keep(); Bell.focus(ctx, this) }
}

@Composable
fun FocusScreen(f: Focus) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    val touch = LocalHapticFeedback.current
    var now by remember { mutableIntStateOf(f.elapsed()) }
    var rest by remember { mutableIntStateOf(f.resting()) }
    LaunchedEffect(f.running, f.breakEnd, f.begun) {
        do { now = f.elapsed(); rest = f.resting(); if (!f.running && rest == 0) break; delay(f.untilNextSecond().coerceIn(1L,1000L)) } while (true)
    }
    var sound by remember { mutableIntStateOf(0) }
    var faceDown by remember { mutableStateOf(false) }
    var panel by remember { mutableStateOf("") }
    var full by remember { mutableStateOf(s.int("clockFull") == 1) }
    var counted by remember { mutableIntStateOf(-1) }
    val player = remember { Nature() }
    LaunchedEffect(sound, f.running) { player.play(if (f.running) sound else 0) }
    DisposableEffect(Unit) { view.keepScreenOn = true; onDispose { player.stop(); view.keepScreenOn = false } }
    // النهاية تصل بإشعار إن ابتعد القارئ. يُستأذن فيه مرة واحدة بعد أن تبدأ أول جلسة لها مدة، والساعة ماضية لا تنتظر الجواب
    val permit = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { if (it) Bell.wake(ctx) }
    LaunchedEffect(f.running) { if (f.running && f.target > 0 && !faceDown && Bell.mayAsk(ctx)) { delay(1200); Bell.asked(ctx); permit.launch(Bell.PERMIT) } }
    var told by remember { mutableStateOf(true) }
    LifecycleResumeEffect(Unit) { Bell.facing = true; told = Bell.allowed(ctx, Bell.END) || Bell.mayAsk(ctx); onPauseOrDispose { Bell.facing = false } }

    // الميل والانقلاب من حسّاس الجاذبية
    var lean by remember { mutableFloatStateOf(0f) }
    var down by remember { mutableStateOf(false) }
    DisposableEffect(Unit) {
        val m = ctx.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val l = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                val flat = abs(e.values[2]) > 8.5f
                val x = e.values[0]
                val y = e.values[1]
                val target = when (view.display?.rotation) {
                    android.view.Surface.ROTATION_90 -> atan2(-y, abs(x).coerceAtLeast(1f))
                    android.view.Surface.ROTATION_180 -> atan2(-x, abs(y).coerceAtLeast(1f))
                    android.view.Surface.ROTATION_270 -> atan2(y, abs(x).coerceAtLeast(1f))
                    else -> atan2(x, abs(y).coerceAtLeast(1f))
                }
                lean += ((if (flat) 0f else target.coerceIn(-.19f,.19f)) - lean) * .14f
                down = e.values[2] < -8.2f
            }
            override fun onAccuracyChanged(a: Sensor?, b: Int) {}
        }
        m.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let { m.registerListener(l, it, SensorManager.SENSOR_DELAY_UI) }
        onDispose { m.unregisterListener(l) }
    }
    LaunchedEffect(down, faceDown, panel) {
        if (!faceDown || panel.isNotEmpty()) return@LaunchedEffect
        delay(700)
        if (down && !f.running && f.resting() == 0) { f.start(); touch.performHapticFeedback(HapticFeedbackType.LongPress) }
        else if (!down && f.running) { f.pause(); touch.performHapticFeedback(HapticFeedbackType.LongPress) }
    }

    val goal = f.target * 60
    val hit = goal > 0 && now >= goal
    var wasHit by remember { mutableStateOf(hit) }
    LaunchedEffect(hit) { // من عاد بعد النهاية بلّغه الإشعار، فلا يُقرع له الجرس متأخرًا
        if (hit && !wasHit && f.running && now - goal < 5) { touch.performHapticFeedback(HapticFeedbackType.LongPress); Chime.ring() }
        wasHit = hit
    }
    var rested by remember { mutableStateOf(false) }
    LaunchedEffect(rest > 0) { if (rest > 0) rested = true else if (rested) { rested = false; if (System.currentTimeMillis() - f.breakEnd < 5000) Chime.ring() } }

    // تُدار الساعة بالإصبع: إن جاوزت نصف الدورة انقلبت وبدأ الوقت
    val turn = remember { Animatable(0f) }
    var flipping by remember { mutableStateOf(false) }
    fun flip() {
        if (flipping || f.running || f.resting() > 0) return
        flipping = true
        scope.launch {
            try {
                turn.animateTo(if (turn.value < 0) -180f else 180f, spring(dampingRatio = .86f, stiffness = 46f, visibilityThreshold = .2f))
                f.start(); now = 0
                turn.snapTo(0f)
            } finally { flipping = false }
            touch.performHapticFeedback(HapticFeedbackType.LongPress)
        }
    }
    var idle by remember { mutableIntStateOf(0) }
    LaunchedEffect(f.running) { idle = 0; while (f.running) { delay(1000); idle++ } }
    val accessibility = ctx.getSystemService(Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager
    val calm = f.running && idle > (if (full) 3 else 12) && panel.isEmpty() && !hit && !accessibility.isTouchExplorationEnabled
    val sleeping by rememberUpdatedState(calm)
    // ملء الشاشة عند العد: لا أشرطة ولا أزرار، ولمسة واحدة تعيدها
    val whole = full && f.running && !hit
    DisposableEffect(whole) {
        val bars = ctx.activity()?.window?.let { androidx.core.view.WindowCompat.getInsetsController(it, view) }
        if (whole) { bars?.systemBarsBehavior = androidx.core.view.WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE; bars?.hide(androidx.core.view.WindowInsetsCompat.Type.systemBars()) }
        onDispose { if (whole) bars?.show(androidx.core.view.WindowInsetsCompat.Type.systemBars()) }
    }
    fun widen(on: Boolean) { full = on; s.set("clockFull", if (on) 1 else 0); if (on) scope.launch { delay(450); idle = 60 } }
    androidx.activity.compose.BackHandler(whole) { widen(false) }
    val orbit = DailyOrbit(s.goal, s.minutes, if (f.begun && rest == 0) now else 0)
    val style = s.sky
    val flare = remember { Animatable(1f) }
    var reached by remember { mutableIntStateOf(orbit.stars) }
    LaunchedEffect(orbit.stars, f.running) {
        val light = f.running && orbit.stars > reached
        reached = orbit.stars
        if (light && android.animation.ValueAnimator.areAnimatorsEnabled()) {
            flare.snapTo(0f)
            flare.animateTo(1f, tween(1150))
        } else flare.snapTo(1f)
    }
    val motion = android.animation.ValueAnimator.areAnimatorsEnabled()
    val flowing = motion && ((f.running && !hit) || rest > 0) && panel != "studio"
    val t by seconds(flowing)
    val g = myGlass()
    val resting = rest == 0 && (!f.begun || !f.running && now == 0 && f.done > 0)
    val fall = rememberFall(flowing)
    val book = s.find(f.book)
    fun finish() {
        if (counted < 0 && f.forgotten()) { f.pause(); panel = "over"; return }
        val m = ((f.elapsed() + 30) / 60).let { if (counted > 0) minOf(it, counted) else it }
        if (book?.own == true && m > 0 && panel != "page") { f.pause(); panel = "page"; return }
        f.reset(); player.stop(); n.back()
        if (m > 0) s.log(m, book)
    }
    val display = clock(if (rest > 0) rest else if (goal == 0) now else abs(goal - now))
    val faint = Color.White.copy(.13f)
    val largeText = LocalDensity.current.fontScale > 1.3f
    val wideSky = LocalConfiguration.current.orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE
    BoxWithConstraints(Modifier.fillMaxSize().clockHorizon(style, .67f, if (wideSky) .75f else .5f, words = if (wideSky) Rect(0f,0f,.56f,1f) else Rect(0f,.5f,1f,1f), moon = if (wideSky) Offset(.6f,.26f) else Offset(.105f,.128f))
        .pointerInput(Unit) {
            awaitPointerEventScope {
                var waking = false
                while (true) {
                    val e = awaitPointerEvent(PointerEventPass.Initial)
                    if (sleeping) waking = true
                    if (waking) e.changes.forEach { it.consume() }
                    if (e.changes.none { it.pressed }) waking = false
                    idle = 0
                }
            }
        }) {
        val bars = WindowInsets.safeDrawing.asPaddingValues()
        val usable = maxHeight - bars.calculateTopPadding() - bars.calculateBottomPadding()
        val width = maxWidth - bars.calculateLeftPadding(LayoutDirection.Ltr) - bars.calculateRightPadding(LayoutDirection.Ltr)
        val wide = width >= 595.dp && width > usable && !largeText && !calm
        val compact = usable < 735.dp || width < 360.dp || largeText
        val rail = if (compact) 12.dp else 20.dp
        val dialWidth = if (wide) (width - rail*3) * .46f else width - rail*2
        val density = LocalDensity.current
        var headHeight by remember { mutableStateOf(54.dp) }
        var captionHeight by remember { mutableStateOf(if (compact) 77.dp else 98.dp) }
        var controlHeight by remember { mutableStateOf(if (compact) 254.dp else 297.dp) }
        val gap = if (compact) 7.dp else 12.dp
        val available = usable - captionHeight - gap - (if (calm) 0.dp else headHeight) -
            (if (wide || calm) 0.dp else controlHeight + gap)
        val ideal = minOf(dialWidth, available.coerceAtLeast(if (wide) 110.dp else 140.dp), if (calm) (if (full) 680.dp else 520.dp) else 428.dp)
        val diameter by animateDpAsState(ideal, tween(360, easing=FastOutSlowInEasing), label="glass-size")
        val scroll = rememberScrollState()
        // Read the clock in the draw phase. The text sleeps until its next boundary.
        val drawn = rememberUpdatedState(if (flowing) -1f else f.sandLevel())
        val level: () -> Float = {
            if (drawn.value >= 0f) drawn.value else {
                t // subscribe only the layer to frame pulses
                f.sandLevel()
            }
        }
        val dial: @Composable () -> Unit = {
            Canvas(Modifier.size(diameter).orbitDial(style, level, { orbit.fraction }, { flare.value })
                .semantics { contentDescription = when {
                    rest > 0 -> "ساعة الاستراحة"
                    resting -> "اقلب الساعة لبدء القراءة"
                    else -> "ساعة رملية، أضأت " + ar(orbit.stars) + " من أربع نجمات"
                } }
                .then(if (resting && !flipping) Modifier.clickable(onClickLabel = "ابدأ القراءة") { flip() } else Modifier)
                .pointerInput(resting, flipping, calm, rest > 0) {
                if (flipping || calm || rest > 0) return@pointerInput
                var last = 0f
                fun angle(o: Offset) = Math.toDegrees(atan2((o.y - size.height / 2).toDouble(), (o.x - size.width / 2).toDouble())).toFloat()
                detectDragGestures(onDragStart = { last = angle(it) }, onDragEnd = {
                    if (resting && abs(turn.value) > 70) flip() else scope.launch { turn.animateTo(0f, spring(dampingRatio = .62f, stiffness = 110f)) }
                }, onDragCancel = { scope.launch { turn.animateTo(0f, tween(240)) } }) { c, _ ->
                    c.consume()
                    var d = angle(c.position) - last
                    if (d > 180) d -= 360 else if (d < -180) d += 360
                    last = angle(c.position)
                    // وهي تعمل لا تُمال إلا قليلًا: دون الميل الذي يحرّك الرمل
                    scope.launch { turn.snapTo(if (resting) (turn.value + d).coerceIn(-184f, 184f) else (turn.value + d * .3f).coerceIn(-20f, 20f)) }
                }
            }) {
                val a = turn.value
                inset(0f, size.height * .115f) {
                    if (resting) turning(g, a, 1.1f, size.width)
                    else rotate(a) { hourglass(g, level(), t, flowing, lean - Math.toRadians(a.toDouble()).toFloat(), if (abs(a) < 2) 1.1f else -1f, fall) }
                }
            }
            Column(Modifier.onSizeChanged { captionHeight = with(density) { it.height.toDp() } }, horizontalAlignment = Alignment.CenterHorizontally) {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                val adjust = !f.begun && !flipping
                Row(Modifier.then(if (adjust) Modifier.clickable(onClickLabel = "تحديد مدة الجلسة") { panel = "duration" } else Modifier)
                    .semantics(mergeDescendants = true) { contentDescription = display }, verticalAlignment = Alignment.CenterVertically) {
                    val font = minOf(if (calm && full) 78 else if (compact || display.length > 5) 42 else 56,
                        (dialWidth.value / (display.length * .76f * LocalDensity.current.fontScale)).toInt().coerceAtLeast(12))
                    // أعرض الأرقام في خط المملكة ٨: خمسمئة واثنان وستون من ألف. الخانة أوسع منه قليلًا فلا يُقصّ
                    for (digit in display) Head(digit.toString(), font, Color(0xfffff7df),
                        Modifier.clearAndSetSemantics {}.width(with(LocalDensity.current) { (font * (if (digit == ':') .3f else .585f)).sp.toDp() }), lines=1, center=true, tall=1.18f)
                }
            }
            Txt(when {
                rest > 0 -> "استراحة  ·  أرِح عينيك قليلًا"
                hit -> if (now == goal) "اكتمل وقت القراءة" else "وقت إضافي بعد " + minutesWord(f.target)
                calm -> orbit.dayLabel
                f.running && goal > 0 -> "المتبقّي من " + minutesWord(f.target)
                f.running -> "وقت مفتوح"
                f.begun && f.done > 0 && now == 0 -> "جولة جديدة حين تشاء"
                f.begun -> "توقّف مؤقت"
                faceDown -> "ضع الهاتف على وجهه لتبدأ"
                else -> "اقلب الساعة بإصبعك أو المسها لتبدأ"
            }, 14, P.honey, center = true)
            }
        }
        val controls: @Composable () -> Unit = {
            Column(Modifier.widthIn(max=470.dp).onSizeChanged { controlHeight = with(density) { it.height.toDp() } }, Arrangement.spacedBy(if (compact) 8.dp else 13.dp), Alignment.CenterHorizontally) {
                if (!f.begun) Row(fill, Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
                    val choices = listOf(15,25,45,60,0)
                    Box(Modifier.weight(1f)) {
                        Segments(listOf("١٥", "٢٥", "٤٥", "٦٠", "مفتوح"), choices.indexOf(f.target)) { if (!flipping) f.aim(choices[it]) }
                    }
                    Round(I.AvTimer, "تحديد مدة الجلسة", if (f.target in choices) Color.White else P.honey, faint, 44) { if (!flipping) panel = "duration" }
                }
                OrbitStrip(orbit, !f.begun, f.target == orbit.session && f.rounds == 1) {
                    if (!flipping) { f.aim(orbit.session); f.plan(1) }
                }
                Row(fill.press { panel = "book" }.border(1.dp, faint, RoundedCornerShape(20.dp)).background(P.night.copy(.42f), RoundedCornerShape(20.dp)).padding(horizontal = 13.dp, vertical = if (compact) 6.dp else 9.dp), Arrangement.spacedBy(13.dp), Alignment.CenterVertically) {
                    if (book != null) Binding(book, Modifier.width(34.dp)) else Icon(I.MenuBook, null, Modifier.padding(6.dp).size(22.dp), P.honey)
                    Column(Modifier.weight(1f)) { Head(book?.title ?: "أي كتاب تقرأ؟", 15, Color.White, lines = 1); Txt(book?.author ?: "اختره ليُحسب له وقتك", 12, Color.White.copy(.75f), lines = 1) }
                    if (book?.readable == true) Box(Modifier.press { val minutes = ((f.elapsed()+30)/60).let { if (f.forgotten()) minOf(it, f.allowed()) else it }; f.reset(); if (minutes > 0) s.log(minutes, book, false); n.back(); n.read(book) }.background(Color.White, CircleShape).padding(horizontal = 16.dp, vertical = 7.dp)) { Txt("اقرأ", 13, P.teal, true) }
                    else Icon(I.ChevronLeft, null, Modifier.size(18.dp), Color.White.copy(.6f))
                }
                Row(fill.padding(bottom = 8.dp), Arrangement.spacedBy(if (compact) 25.dp else 34.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                    val ending = f.begun
                    Round(if (!ending) I.EditCalendar else if (now >= 30) I.Check else I.Close, if (!ending) "سجّل وقتًا مضى" else if (now >= 30) "أنهِ الجلسة" else "ألغِ", Color.White, faint, 52) {
                        if (!flipping) { if (!ending) panel = "manual" else if (f.elapsed() >= 30) finish() else panel = "discard" }
                    }
                    val coffee = hit && f.done + 1 < f.rounds
                    Box(Modifier.size(if (compact) 66.dp else 76.dp).press(!flipping) {
                        if (rest > 0) { rested = false; rest = 0; f.start() }
                        else if (resting) flip()
                        else if (coffee && f.forgotten()) finish()
                        else if (coffee) { val m = (f.elapsed() + 30) / 60; f.breathe(); now = 0; rest = 300; s.log(m, book, false)
                            newSky(s.allMinutes, m)?.let { s.notice = "فتحت سماء «" + skyRewards[it].name + "»" } }
                        else if (f.running) f.pause() else f.start()
                    }.shadow(18.dp, CircleShape, ambientColor = P.night, spotColor = P.night).background(goldLeaf, CircleShape).semantics { contentDescription = if (!f.begun) "ابدأ" else if (rest > 0) "تخطّ الاستراحة" else if (coffee) "استراحة ٥ دقائق" else if (f.running) "توقّف" else "أكمل" }, Alignment.Center) {
                        Icon(if (coffee) I.Coffee else if (f.running) I.Pause else I.PlayArrow, null, Modifier.size(28.dp), Color(0xff3A2903))
                    }
                    Round(if (sound == 0) I.Mute else listOf(I.Rain, I.Wave, I.Fire)[sound - 1], listOf("صمت", "مطر", "موج", "نار")[sound], if (sound > 0) P.honey else Color.White, faint, 52) { panel = "sound" }
                }
            }
        }
        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing).verticalScroll(scroll)
            .heightIn(min = usable.coerceAtLeast(0.dp)).padding(horizontal = rail), horizontalAlignment = Alignment.CenterHorizontally) {
            if (!calm) Row(Modifier.widthIn(max=850.dp).fillMaxWidth().heightIn(min=54.dp).onSizeChanged { headHeight = with(density) { it.height.toDp() } }, Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
                Round(I.ArrowForward, "رجوع", Color.White, faint, 44) { n.back() }
                Head(if (f.rounds > 1 && f.begun) "الجولة " + ar((f.done + 1).coerceAtMost(f.rounds)) + " من " + ar(f.rounds) else "ساعة القراءة", 18, Color.White, Modifier.weight(1f), lines=2)
                Round(I.HourglassTop, "الساعات والرمل", Color.White, faint, 44) { panel = "studio" }
                if (f.running) Round(if (full) I.FullscreenExit else I.Fullscreen, if (full) "اخرج من ملء الشاشة" else "ملء الشاشة", if (full) P.honey else Color.White, faint, 44) { widen(!full) }
                else Round(I.Palette, "سماء القراءة", Color.White, faint, 44) { panel = "sky" }
                Round(I.Filter, "خيارات الجلسة", Color.White, faint, 44) { panel = "more" }
            }
            Spacer(Modifier.weight(1f))
            if (wide) {
                Row(Modifier.widthIn(max=1024.dp).fillMaxWidth(), Arrangement.spacedBy(rail), Alignment.CenterVertically) {
                    Column(Modifier.weight(.46f), horizontalAlignment = Alignment.CenterHorizontally) { dial() }
                    Box(Modifier.weight(.54f), Alignment.Center) { controls() }
                }
                Spacer(Modifier.weight(1f))
            } else {
                dial()
                Spacer(Modifier.weight(if (calm) 1f else 1.4f))
                if (!calm) { Spacer(Modifier.height(gap)); controls() }
            }
        }
    }
    when (panel) {
        "studio" -> ClockStudio { panel = "" }
        "sky" -> Sheet("سماء القراءة", { panel = "" }) { SkyCollection(true); Big("العودة للساعة") { panel = "" } }
        "duration" -> Sheet("مدة الجلسة", { panel = "" }) {
            var chosen by remember { mutableStateOf(ar(f.target.takeIf { it > 0 } ?: orbit.session)) }
            val count = chosen.toIntOrNull() ?: 0
            Txt("اختر من دقيقة إلى ١٨٠ دقيقة. يمكنك تغييرها قبل البدء.", 15, P.muted)
            Row(fill, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Round(I.Remove, "أنقص دقيقة", size=46) { chosen = ar((count - 1).coerceIn(1,180)) }
                Box(Modifier.weight(1f)) {
                    Field(chosen, "عدد الدقائق", 3, keyboard=KeyboardType.Number) { chosen = it.filter(Char::isDigit) }
                }
                Round(I.Add, "أضف دقيقة", size=46) { chosen = ar((count + 1).coerceIn(1,180)) }
            }
            Big("ضبط المدة", enabled=count in 1..180) { f.aim(count); panel = "" }
            Big(orbit.shortLabel, kind=1) { f.aim(orbit.session); f.plan(1); panel = "" }
        }
        "discard" -> Sheet(if (f.done > 0) "إنهاء الجولات؟" else "إلغاء الجلسة؟", { panel = "" }) {
            Txt(if (f.done > 0) "حُفظت الجولات المكتملة. سيتوقف المؤقّت الآن." else "تُحسب أول دقيقة بعد مرور ثلاثين ثانية.",15,P.muted)
            Big("العودة إلى الساعة") { panel = "" }
            Big("إنهاء دون حفظ", kind=1) { val exit = f.done > 0; panel = ""; f.reset(); if (exit) n.back() }
        }
        "manual" -> Sheet("سجّل وقتًا مضى", { panel = "" }) {
            var m by remember { mutableStateOf("") }
            Txt("قرأت بعيدًا عن التطبيق؟ أضف الدقائق إلى يومك.", 15, P.muted)
            Field(m, "عدد الدقائق", 3, keyboard = KeyboardType.Number) { m = it.filter(Char::isDigit) }
            Big("أضف", enabled = (m.toIntOrNull() ?: 0) in 1..300) { panel = ""; n.back(); s.log(m.toInt(), book) }
        }
        "more" -> Sheet("خيارات الجلسة", { panel = "" }) {
            if (!f.begun) Line(I.AvTimer, "مدة الجلسة", if (f.target == 0) "وقت مفتوح" else minutesWord(f.target)) { panel = "duration" }
            Txt(if (f.target == 0) "حدّد مدة الجلسة أولًا لتقسيمها إلى جولات" else "جولات بينها استراحة خمس دقائق", 14, P.muted)
            Chips(listOf("جولة واحدة", "جولتان", "٣ جولات", "٤ جولات"), f.rounds - 1) { if (!f.begun && f.target > 0) f.plan(it + 1) else if (!f.begun) panel = "duration" else s.notice = "غيّر الجولات قبل أن تبدأ" }
            Toggle("ملء الشاشة عند العد", full) { full = it; s.set("clockFull", if (it) 1 else 0) }
            Toggle("ابدأ بقلب الهاتف على وجهه", faceDown) { faceDown = it }
            if (!told) Line(I.Info, "الإشعارات مغلقة، فلن يصلك تنبيه انتهاء الجلسة", "افتحها") { Bell.settings(ctx) }
            Line(I.Palette, "سماء القراءة") { panel = "sky" }
            Line(I.Goal, "وِردي اليومي", minutesWord(s.goal)) { panel = ""; n.ask("goal") }
            Line(I.Insights, "رحلتي") { panel = ""; n.open("journey") }
        }
        "sound" -> Sheet("صوت يرافقك", { panel = "" }) {
            listOf(Triple(I.Mute, "صمت", 0), Triple(I.Rain, "مطر", 1), Triple(I.Wave, "موج", 2), Triple(I.Fire, "نار", 3)).forEach { (i, l, k) -> Pick(i, l, "", sound == k) { sound = k; panel = "" } }
            Txt("يعمل الصوت حين تبدأ الساعة.", 13, P.muted)
        }
        "book" -> Sheet("ماذا تقرأ؟", { panel = "" }) {
            Pick(I.HourglassTop, "بلا كتاب محدّد", "", f.book.isBlank()) { f.read(null); panel = "" }
            (s.all.filter { it.own } + s.recent()).distinctBy { it.id }.take(12).forEach { b -> Pick(if (b.own) I.MenuBook else I.AutoStories, b.title, b.author, f.book == b.id) { f.read(b); panel = "" } }
            Big("أضف كتابًا ورقيًّا", I.Add, kind = 1) { panel = "own" }
        }
        "own" -> OwnBookSheet({ panel = "" }) { f.read(it); panel = "" }
        "over" -> Sheet("هل كنت تقرأ كل هذا الوقت؟", { panel = "" }) {
            val whole_ = (f.elapsed() + 30) / 60
            Txt("مضى على الساعة ${minutesWord(whole_)}" + (if (f.target > 0) "، وكنت حددت ${minutesWord(f.target)}." else ".") + " إن كنت نسيتها فاحسب ما قرأته وحده.", 15, P.muted)
            Big("نعم، احسبها كلها") { counted = whole_; panel = ""; finish() }
            Big("احسب ${minutesWord(f.allowed())} فقط", kind = 1) { counted = f.allowed(); panel = ""; finish() }
        }
        "page" -> Sheet("أين وصلت؟", { panel = "" }) {
            val b = book ?: return@Sheet
            var p by remember { mutableStateOf("") }
            Txt(b.title, 16, P.muted)
            Field(p, if (b.length > 0) "رقم الصفحة من ${ar(b.length)}" else "رقم الصفحة", 5, keyboard = KeyboardType.Number) { p = it.filter(Char::isDigit) }
            Big("احفظ الجلسة") { p.toIntOrNull()?.let { s.reach(b, it) }; finish() }
            Big("لا أذكر الصفحة", kind = 1) { finish() }
        }
    }
}

@Composable
private fun Segments(labels: List<String>, on: Int, pick: (Int) -> Unit) {
    Row(fill.border(1.dp,Color.White.copy(.16f),CircleShape).background(P.night.copy(.42f), CircleShape).padding(4.dp)) {
        labels.forEachIndexed { i, l ->
            Box(Modifier.weight(1f).heightIn(min=42.dp).semantics { selected = i == on; contentDescription = if (i == labels.lastIndex) "وقت مفتوح" else "$l دقيقة" }.press { pick(i) }.then(if (i == on) Modifier.background(goldLeaf, CircleShape) else Modifier).padding(vertical = 9.dp), Alignment.Center) { Txt(l, 14, if (i == on) Color(0xff3A2903) else Color.White, i == on, lines = 1, tall = 1.35f) }
        }
    }
}

@Composable
fun Pick(icon: ImageVector, title: String, line: String, on: Boolean, act: () -> Unit) {
    Row(fill.press(act = act).background(if (on) P.soft else P.card, RoundedCornerShape(18.dp)).padding(horizontal = 16.dp, vertical = 12.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Icon(icon, null, Modifier.size(21.dp), P.link)
        Column(Modifier.weight(1f)) { Txt(title, 15, P.ink, lines = 2); if (line.isNotBlank()) Txt(line, 13, P.muted, lines = 1) }
        if (on) Icon(I.Check, null, Modifier.size(20.dp), P.amber)
    }
}

/** جرس قصير عند تمام الوقت: ثلاث نغمات متخافتة تُولَّد في الجهاز. */
object Chime {
    fun ring() {
        Thread {
            runCatching {
                val rate = 32000
                val n = rate * 2
                val d = ShortArray(n)
                for (i in 0 until n) {
                    val t = i / rate.toDouble()
                    var v = 0.0
                    listOf(0.0 to 784.0, .22 to 1046.5, .44 to 1318.5).forEach { (at, hz) -> val x = t - at; if (x > 0) v += (sin(2 * PI * hz * x) + .35 * sin(2 * PI * hz * 2.76 * x) * exp(-x * 7)) * exp(-x * 3.1) * .22 }
                    d[i] = (v * 14000).toInt().coerceIn(-32000, 32000).toShort()
                }
                val a = AudioTrack.Builder().setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                    .setAudioFormat(AudioFormat.Builder().setSampleRate(rate).setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                    .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(n * 2).build()
                a.write(d, 0, n); a.play(); Thread.sleep(2200); a.release()
            }
        }.apply { isDaemon = true }.start()
    }
}

/** أصوات طبيعة تُولَّد في الجهاز نفسه: ضجيج مُرشَّح، بلا ملفات ولا موسيقى. */
class Nature {
    @Volatile private var kind = 0
    private var thread: Thread? = null
    fun stop() = play(0)
    fun play(k: Int) {
        if (k == kind) return
        kind = k
        if (k != 0 && thread?.isAlive != true) thread = Thread(::run).apply { isDaemon = true; start() }
    }
    private fun run() {
        val rate = 32000
        val min = AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val track = try {
            AudioTrack.Builder().setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                .setAudioFormat(AudioFormat.Builder().setSampleRate(rate).setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setBufferSizeInBytes(maxOf(min, rate / 2)).build()
        } catch (e: Exception) { return }
        val r = java.util.Random()
        val buf = ShortArray(2048)
        var low = 0f; var low2 = 0f; var high = 0f; var n = 0L; var vol = 0f; var pop = 0f; var last = 0
        try {
            track.play()
            while (true) {
                val k = kind
                if (k == 0 && vol < .002f) break
                if (k != 0) last = k
                for (i in buf.indices) {
                    val w = r.nextFloat() * 2 - 1
                    vol += ((if (k == 0) 0f else 1f) - vol) * .00006f * (if (k == 0) 6 else 1)
                    val x = when (last) {
                        1 -> { // مطر: ضجيج ناعم وقطرات متفرقة
                            low += (w - low) * .22f; high += (low - high) * .02f
                            if (r.nextInt(2600) == 0) pop = .35f + r.nextFloat() * .4f
                            pop *= .985f
                            (low - high) * .42f + pop * w * .28f
                        }
                        2 -> { // موج: موجتان بطيئتان لا تتطابقان
                            val t = n / rate.toFloat()
                            low += (w - low) * .06f; low2 += (low - low2) * .10f
                            val a = (.5f + .5f * sin(t * .62f)).pow(2) * .8f + (.5f + .5f * sin(t * .37f + 1.4f)).pow(3) * .6f + .12f
                            low2 * 2.1f * a
                        }
                        else -> { // نار: هدير خافت وطقطقة
                            low += (w - low) * .018f
                            if (r.nextInt(5200) == 0) pop = .5f + r.nextFloat() * .5f
                            pop *= .955f
                            low * 2.2f + pop * w * .5f
                        }
                    }
                    n++
                    buf[i] = (x.coerceIn(-1f, 1f) * vol * 15000).toInt().toShort()
                }
                track.write(buf, 0, buf.size)
            }
        } finally { runCatching { track.stop() }; track.release() }
    }
}

// ================================================================ حصاد الجلسة
@Composable
fun HarvestScreen(h: Harvest, close: () -> Unit) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    val t by seconds(true)
    val rise = remember { Animatable(0f) }
    LaunchedEffect(h) { rise.animateTo(1f, tween(1600, easing = FastOutSlowInEasing)) }
    val g = myGlass()
    val m = h.grains // the minutes actually credited by the reader, including partial minutes
    val skyWon = newSky(s.allMinutes, m)
    val style = skyWon ?: s.sky
    val orbit = DailyOrbit(s.goal, s.minutes, 0)
    val quiet = Color.White.copy(.83f)
    BoxWithConstraints(Modifier.fillMaxSize().clockHorizon(style, .67f, words = Rect(0f,.44f,1f,1f), moon = Offset(.13f,.10f), lowSun = false).clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {}) {
        val high = minOf(maxWidth - 48.dp, maxHeight * .335f, 320.dp).coerceAtLeast(116.dp)
        Canvas(Modifier.fillMaxSize()) { dust(t, count = if (h.goalHit) 82 else 36) }
        Column(Modifier.align(Alignment.Center).widthIn(max=560.dp).fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)
            .verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 18.dp),
            Arrangement.spacedBy(12.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
            Canvas(Modifier.size(high).orbitDial(style, { orbit.fraction * rise.value }, { orbit.fraction * rise.value }, { rise.value })) {
                inset(0f,size.height*.115f) { hourglass(g, orbit.fraction * rise.value, t, rise.value < 1f, glow=1.2f) }
            }
            Head(if (h.goalHit) "اكتمل وِردك اليوم" else "جلسة مباركة", 28, Color.White, center = true)
            if (h.book != null) Txt(h.book.title, 15, P.honey, center = true, lines = 2)
            Row(fill.padding(vertical = 8.dp), Arrangement.SpaceEvenly) {
                Fact(ar(counting(m)), unit(m, "دقائق", "دقيقة"), color = Color.White, quiet = quiet)
                if (h.pages > 0) Fact(ar(counting(h.pages)), unit(h.pages, "صفحات", "صفحة"), color = Color.White, quiet = quiet)
                if (h.words > 0) Fact(ar(counting(h.words)), unit(h.words, "كلمات", "كلمة"), color = Color.White, quiet = quiet)
                Fact("+" + ar(counting(h.grains)), unit(h.grains, "حبّات", "حبّة"), color = P.honey, quiet = quiet)
            }
            if (skyWon != null) RewardButton("فتحت سماء «" + skyRewards[skyWon].name + "»", s.sky == skyWon) {
                s.set("readingSky", skyWon)
            }
            s.won.forEach { p ->
                RewardButton("فتحت «" + p.name + "»", if (p.sand) g.sand == p.id else g.kind == p.id) { s.set(if (p.sand) "readingSand" else "glass", p.id) }
            }
            val next = s.nextReward()
            if (next != null) Column(fill.background(P.night.copy(.52f), round).padding(16.dp), Arrangement.spacedBy(8.dp)) {
                Txt(next.label, 14, Color.White)
                Meter(next.fraction, if (next.isSky) Color(0xff88E5CF) else P.gold, Color.White.copy(.2f))
            }
            Spacer(Modifier.height(4.dp))
            Big("تمّ", kind = 2) { close() }
            Row(fill, Arrangement.spacedBy(10.dp)) {
                if (h.book != null) Ghost("دوّن فائدة", Modifier.weight(1f)) { val b = h.book; close(); n.ask("note", b) }
                Ghost("شارك الحصاد", Modifier.weight(1f)) { shareHarvest(ctx, g, m, h.pages, s.streak, h.book?.title.orEmpty()) }
            }
        }
    }
}

@Composable
private fun RewardButton(label: String, applied: Boolean, apply: () -> Unit) {
    Row(fill.clip(round).background(Color(0xA10B2332)).border(1.dp,P.honey.copy(.38f),round).press(!applied) { apply() }
        .padding(horizontal=15.dp,vertical=13.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Icon(if(applied) I.CheckCircle else I.Spark, null, Modifier.size(21.dp), P.honey)
        Head(label, 16, Color.White, Modifier.weight(1f))
        Txt(if (applied) "مُفعّلة" else "استخدمها", 14, P.honey, true)
    }
}

@Composable
fun Ghost(title: String, mod: Modifier = fill, act: () -> Unit) {
    Box(mod.heightIn(min = 50.dp).press(act = act).background(Color.White.copy(.13f), CircleShape), Alignment.Center) { Txt(title, 15, Color.White, true) }
}

/** ختم الكتاب. */
@Composable
fun Finished(b: Book) {
    val s = lib
    val n = nav
    val t by seconds(true)
    val pop = remember { Animatable(.6f) }
    LaunchedEffect(Unit) { pop.animateTo(1f, spring(dampingRatio = .5f, stiffness = 120f)) }
    Box(Modifier.fillMaxSize().dial(.5f, 290.dp, 0f, 50.dp, 44)) {
        Canvas(Modifier.fillMaxSize()) { dust(t, count = 120) }
        Column(Modifier.fillMaxSize().systemBarsPadding().padding(26.dp), Arrangement.spacedBy(14.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
            Binding(b, Modifier.width(180.dp).graphicsLayer { scaleX = pop.value; scaleY = pop.value; rotationZ = (1 - pop.value) * -14 })
            Spacer(Modifier.height(10.dp))
            Head("مبارك الختم", 34, Color.White, center = true)
            Txt("الكتاب ${ar(s.finished)} في ما ختمته", 16, P.honey, center = true)
            val m = s.int("bs-" + b.id) / 60
            if (m > 0) Txt("قضيت معه ${hours(m)}", 15, Color.White.copy(.85f))
            Spacer(Modifier.height(10.dp))
            Big("اكتب ما بقي معك", I.EditNote, kind = 2) { n.back(); n.ask("note", b) }
            Ghost("اختر كتابك القادم") { n.back(); n.open("choose") }
            Ghost("شارك الختم") { shareCard("ختمت كتاب\n${b.title}", b.author, "وقتي ثمين") }
            Ghost("رجوع") { n.back() }
        }
    }
}
