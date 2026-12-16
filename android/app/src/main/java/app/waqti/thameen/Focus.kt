package app.waqti.thameen

import android.content.Context
import android.hardware.*
import android.media.*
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
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import kotlin.math.*

/**
 * ساعة القراءة الحرّة، للكتاب الورقي أو أي كتاب خارج التطبيق.
 * يُحفظ وقت البدء على الجهاز، فتبقى الساعة صحيحة لو أُغلق التطبيق أو الشاشة.
 */
@Stable
class Focus(private val ctx: Context) {
    private val p = ctx.getSharedPreferences("focus", 0)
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
    /** ثواني الجلسة. ساعة الحائط هي المرجع، ولا تُقبل أكثر من ست ساعات متصلة. */
    fun elapsed() = ((held + if (running) (System.currentTimeMillis() - from).coerceAtLeast(0) else 0) / 1000).coerceAtMost(21600).toInt()
    fun resting() = ((rest - System.currentTimeMillis()) / 1000).coerceAtLeast(0).toInt()
    private fun keep() = p.edit().putBoolean("run", running).putBoolean("begun", begun).putLong("from", from).putLong("held", held).putInt("target", target).putString("book", book).putInt("rounds", rounds).putInt("done", done).putLong("rest", rest).apply()
    fun aim(m: Int) { target = m; keep(); if (running) Bell.focus(ctx, this) }
    fun read(b: Book?) { book = b?.id.orEmpty(); keep() }
    fun plan(n: Int) { rounds = n; done = 0; keep() }
    fun start() { if (running) return; rest = 0; from = System.currentTimeMillis(); running = true; begun = true; keep(); Bell.focus(ctx, this) }
    fun pause() { if (!running) return; held += (System.currentTimeMillis() - from).coerceAtLeast(0); running = false; keep(); Bell.quiet(ctx) }
    fun reset() { running = false; begun = false; held = 0; done = 0; rest = 0; keep(); Bell.quiet(ctx) }
    /** أنهى جولة: تُحفظ دقائقها وتبدأ استراحة خمس دقائق. */
    fun breathe() { running = false; held = 0; done++; rest = System.currentTimeMillis() + 300_000; keep(); Bell.quiet(ctx) }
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
    LaunchedEffect(f.running) { while (true) { now = f.elapsed(); rest = f.resting(); delay(200) } }
    var sound by remember { mutableIntStateOf(0) }
    var faceDown by remember { mutableStateOf(false) }
    var panel by remember { mutableStateOf("") }
    val player = remember { Nature() }
    LaunchedEffect(sound, f.running) { player.play(if (f.running) sound else 0) }
    DisposableEffect(Unit) { view.keepScreenOn = true; onDispose { player.stop(); view.keepScreenOn = false } }

    // الميل والانقلاب من حسّاس الجاذبية
    var lean by remember { mutableFloatStateOf(0f) }
    var down by remember { mutableStateOf(false) }
    DisposableEffect(Unit) {
        val m = ctx.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val l = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                val flat = abs(e.values[2]) > 8.5f
                lean += ((if (flat) 0f else atan2(e.values[0], abs(e.values[1]).coerceAtLeast(1f))) - lean) * .09f
                down = e.values[2] < -8.2f
            }
            override fun onAccuracyChanged(a: Sensor?, b: Int) {}
        }
        m.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let { m.registerListener(l, it, SensorManager.SENSOR_DELAY_UI) }
        onDispose { m.unregisterListener(l) }
    }
    LaunchedEffect(down, faceDown) {
        if (!faceDown) return@LaunchedEffect
        delay(700)
        if (down && !f.running) { f.start(); touch.performHapticFeedback(HapticFeedbackType.LongPress) }
        else if (!down && f.running) { f.pause(); touch.performHapticFeedback(HapticFeedbackType.LongPress) }
    }

    val goal = f.target * 60
    val part = if (goal == 0) (now % 3600) / 3600f else (now.toFloat() / goal).coerceAtMost(1f)
    val hit = goal > 0 && now >= goal
    LaunchedEffect(hit) { if (hit && f.running) { touch.performHapticFeedback(HapticFeedbackType.LongPress); Chime.ring() } }
    var rested by remember { mutableStateOf(false) }
    LaunchedEffect(rest > 0) { if (rest > 0) rested = true else if (rested) { rested = false; Chime.ring() } }

    // تُدار الساعة بالإصبع: إن جاوزت نصف الدورة انقلبت وبدأ الوقت
    val turn = remember { Animatable(0f) }
    fun flip() {
        scope.launch {
            turn.animateTo(if (turn.value < 0) -180f else 180f, spring(dampingRatio = .86f, stiffness = 46f, visibilityThreshold = .2f))
            f.start(); now = 0
            turn.snapTo(0f)
            touch.performHapticFeedback(HapticFeedbackType.LongPress)
        }
    }
    var idle by remember { mutableIntStateOf(0) }
    LaunchedEffect(f.running) { idle = 0; while (f.running) { delay(1000); idle++ } }
    val calm = f.running && idle > 12 && panel.isEmpty()
    val veil by animateFloatAsState(if (calm) 0f else 1f, tween(900), label = "calm")
    val t by seconds(true)
    val g = myGlass()
    // قبل القلب: الرمل كله ساكن في الأسفل، كأي ساعة رملية لم تُقلب بعد
    val resting = !f.begun || !f.running && now == 0
    val fall = rememberFall(f.running && !hit)
    val book = s.find(f.book)
    fun finish() {
        val m = (now + 30) / 60
        if (book?.own == true && m > 0 && panel != "page") { f.pause(); panel = "page"; return }
        f.reset(); player.stop(); n.back()
        if (m > 0) s.log(m, book)
    }
    val light by tiltLight()
    val faint = Color.White.copy(.13f)
    BoxWithConstraints(Modifier.fillMaxSize().pointerInput(Unit) { awaitPointerEventScope { while (true) { awaitPointerEvent(PointerEventPass.Initial); idle = 0 } } }) {
        val bar = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
        val area = (maxHeight * .50f).coerceAtMost(460.dp)
        Box(Modifier.fillMaxSize().dial(.5f, bar + 58.dp + area / 2, 0f, 60.dp, 46) { light })
        Canvas(Modifier.fillMaxSize()) { dust(t, count = 30) }
        Column(Modifier.fillMaxSize().systemBarsPadding().padding(horizontal = 22.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Row(fill.padding(top = 8.dp).height(50.dp).alpha(veil), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                Round(I.ArrowForward, "رجوع", Color.White, faint) { n.back() }
                Head(if (f.rounds > 1 && f.begun) "الجولة ${ar((f.done + 1).coerceAtMost(f.rounds))} من ${ar(f.rounds)}" else "الساعة", 18, Color.White)
                Round(I.Filter, "خيارات الجلسة", Color.White, faint) { panel = "more" }
            }
            Canvas(Modifier.height(area).fillMaxWidth().semantics { contentDescription = "ساعة رملية. أدرها بإصبعك لتبدأ" }.pointerInput(resting) {
                var last = 0f
                fun angle(o: Offset) = Math.toDegrees(atan2((o.y - size.height / 2).toDouble(), (o.x - size.width / 2).toDouble())).toFloat()
                detectDragGestures(onDragStart = { last = angle(it) }, onDragEnd = {
                    if (resting && abs(turn.value) > 70) flip() else scope.launch { turn.animateTo(0f, spring(dampingRatio = .45f, stiffness = 110f)) }
                }) { c, _ ->
                    c.consume()
                    var d = angle(c.position) - last
                    if (d > 180) d -= 360 else if (d < -180) d += 360
                    last = angle(c.position)
                    // وهي تعمل لا تُمال إلا قليلًا: دون الميل الذي يحرّك الرمل
                    scope.launch { turn.snapTo(if (resting) (turn.value + d).coerceIn(-184f, 184f) else (turn.value + d * .3f).coerceIn(-20f, 20f)) }
                }
            }) {
                val a = turn.value
                if (resting) turning(g, a, 1.1f, size.width + 40.dp.toPx())
                else rotate(a) { hourglass(g, part, t, f.running && !hit, lean - Math.toRadians(a.toDouble()).toFloat(), if (abs(a) < 2) 1.1f else -1f, fall) }
            }
            Head(if (rest > 0) clock(rest) else clock(if (goal > 0 && !hit) goal - now else now), 54, Color.White, lines = 1, tall = 1.25f)
            Txt(
                when {
                    rest > 0 -> "استراحة. أرِح عينيك وانظر إلى البعيد"
                    hit -> "أتممت ${minutesWord(f.target)}، وما زلت تقرأ"
                    f.running && goal > 0 -> "مضى ${if (now < 60) "أقل من دقيقة" else minutesWord(now / 60)}"
                    f.running -> "وقت مفتوح"
                    f.begun && f.done > 0 && now == 0 -> "جولة جديدة حين تشاء"
                    f.begun -> "متوقفة"
                    faceDown -> "ضع الهاتف على وجهه لتبدأ"
                    else -> "أدر الساعة بإصبعك لتبدأ"
                }, 14, P.honey, center = true
            )
            Spacer(Modifier.weight(1f))
            Column(Modifier.alpha(veil), Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally) {
                if (!f.begun) Segments(listOf("١٥", "٢٥", "٤٥", "٦٠", "مفتوح"), listOf(15, 25, 45, 60, 0).indexOf(f.target)) { f.aim(listOf(15, 25, 45, 60, 0)[it]) }
                Row(fill.press { panel = "book" }.background(P.night.copy(.42f), RoundedCornerShape(20.dp)).padding(horizontal = 13.dp, vertical = 10.dp), Arrangement.spacedBy(13.dp), Alignment.CenterVertically) {
                    if (book != null) Binding(book, Modifier.width(34.dp)) else Icon(I.MenuBook, null, Modifier.padding(6.dp).size(22.dp), P.honey)
                    Column(Modifier.weight(1f)) { Head(book?.title ?: "أي كتاب تقرأ؟", 15, Color.White, lines = 1); Txt(book?.author ?: "اختره ليُحسب له وقتك", 12, Color.White.copy(.75f), lines = 1) }
                    if (book?.readable == true) Box(Modifier.press { f.reset(); n.back(); n.read(book) }.background(Color.White, CircleShape).padding(horizontal = 16.dp, vertical = 7.dp)) { Txt("اقرأ", 13, P.teal, true) }
                    else Icon(I.ChevronLeft, null, Modifier.size(18.dp), Color.White.copy(.6f))
                }
                Row(fill.padding(bottom = 16.dp), Arrangement.spacedBy(30.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                    val ending = f.begun && (now > 0 || f.done > 0)
                    Round(if (!ending) I.EditCalendar else if (now >= 30) I.Check else I.Close, if (!ending) "سجّل وقتًا مضى" else if (now >= 30) "أنهِ الجلسة" else "ألغِ", Color.White, faint, 52) {
                        if (!ending) panel = "manual" else if (now >= 30) finish() else { f.reset(); if (f.done > 0) n.back() }
                    }
                    val coffee = hit && f.done + 1 < f.rounds
                    Box(Modifier.size(76.dp).press {
                        if (!f.begun || !f.running && now == 0) flip()
                        else if (coffee) { val m = (now + 30) / 60; f.breathe(); s.log(m, book, false) }
                        else if (f.running) f.pause() else f.start()
                    }.shadow(18.dp, CircleShape, ambientColor = P.night, spotColor = P.night).background(goldLeaf, CircleShape).semantics { contentDescription = if (!f.begun) "ابدأ" else if (coffee) "استراحة ٥ دقائق" else if (f.running) "توقّف" else "أكمل" }, Alignment.Center) {
                        Icon(if (coffee) I.Coffee else if (f.running) I.Pause else I.PlayArrow, null, Modifier.size(28.dp), Color(0xff3A2903))
                    }
                    Round(if (sound == 0) I.Mute else listOf(I.Rain, I.Wave, I.Fire)[sound - 1], listOf("صمت", "مطر", "موج", "نار")[sound], if (sound > 0) P.honey else Color.White, faint, 52) { panel = "sound" }
                }
            }
        }
    }
    when (panel) {
        "manual" -> Sheet("سجّل وقتًا مضى", { panel = "" }) {
            var m by remember { mutableStateOf("") }
            Txt("قرأت بعيدًا عن التطبيق؟ أضف الدقائق إلى يومك.", 15, P.muted)
            Field(m, "عدد الدقائق", 3, keyboard = KeyboardType.Number) { m = it.filter(Char::isDigit) }
            Big("أضف", enabled = (m.toIntOrNull() ?: 0) in 1..300) { panel = ""; n.back(); s.log(m.toInt(), book) }
        }
        "more" -> Sheet("خيارات الجلسة", { panel = "" }) {
            Txt("جولات بينها استراحة خمس دقائق", 14, P.muted)
            Chips(listOf("جولة واحدة", "جولتان", "٣ جولات", "٤ جولات"), f.rounds - 1) { if (!f.begun) f.plan(it + 1) else s.notice = "غيّر الجولات قبل أن تبدأ" }
            Toggle("ابدأ بقلب الهاتف على وجهه", faceDown) { faceDown = it }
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
        "page" -> Sheet("أين وصلت؟", { panel = "" }) {
            val b = book!!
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
    Row(fill.background(P.night.copy(.42f), CircleShape).padding(4.dp)) {
        labels.forEachIndexed { i, l ->
            Box(Modifier.weight(1f).press { pick(i) }.then(if (i == on) Modifier.background(goldLeaf, CircleShape) else Modifier).padding(vertical = 9.dp), Alignment.Center) { Txt(l, 14, if (i == on) Color(0xff3A2903) else Color.White, i == on, lines = 1, tall = 1.35f) }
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
    val m = (h.seconds + 30) / 60
    val quiet = Color.White.copy(.75f)
    BoxWithConstraints(Modifier.fillMaxSize().clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {}) {
        val high = (maxHeight * .36f).coerceAtMost(330.dp)
        Box(Modifier.fillMaxSize().dial(.5f, maxHeight * .28f, 0f, 50.dp, 44))
        Canvas(Modifier.fillMaxSize()) { dust(t, count = if (h.goalHit) 110 else 46) }
        Column(Modifier.fillMaxSize().systemBarsPadding().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 18.dp), Arrangement.spacedBy(12.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
            Canvas(Modifier.size(high * .62f, high)) { hourglass(g, (s.minutes.toFloat() / s.goal).coerceIn(0f, 1f) * rise.value, t, rise.value < 1f, glow = 1.2f) }
            Head(if (h.goalHit) "اكتمل وِردك اليوم" else "جلسة مباركة", 28, Color.White, center = true)
            if (h.book != null) Txt(h.book.title, 15, P.honey, center = true, lines = 2)
            Row(fill.padding(vertical = 8.dp), Arrangement.SpaceEvenly) {
                Fact(ar(counting(m)), "دقيقة", color = Color.White, quiet = quiet)
                if (h.pages > 0) Fact(ar(counting(h.pages)), "صفحة", color = Color.White, quiet = quiet)
                if (h.words > 0) Fact(ar(counting(h.words)), "كلمة", color = Color.White, quiet = quiet)
                Fact("+" + ar(counting(h.grains)), "حبّة", color = P.honey, quiet = quiet)
            }
            val next = glasses.getOrNull(unlocked(s.grains) + 1)
            if (next != null) Column(fill.background(P.night.copy(.42f), round).padding(18.dp), Arrangement.spacedBy(8.dp)) {
                val prev = glasses[unlocked(s.grains)].need
                Meter((s.grains - prev).toFloat() / (next.need - prev), P.gold, Color.White.copy(.16f))
                Txt("بقي ${grainsWord(next.need - s.grains)} لتفتح «${next.name}»", 14, Color.White)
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
fun Ghost(title: String, mod: Modifier = fill, act: () -> Unit) {
    Box(mod.heightIn(min = 50.dp).press(act = act).background(Color.White.copy(.13f), CircleShape), Alignment.Center) { Txt(title, 15, Color.White, true) }
}

/** ختم الكتاب. */
@Composable
fun Finished(b: Book) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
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
            Ghost("شارك الختم") { shareCard(ctx, "ختمت كتاب\n${b.title}", b.author, "وقتي ثمين") }
            Ghost("رجوع") { n.back() }
        }
    }
}
