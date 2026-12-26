package app.waqti.thameen

import android.animation.ValueAnimator
import android.graphics.BitmapFactory
import android.os.Build
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.*
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt

/** لون أول لحظة في الافتتاحية، وهو لون شاشة الإقلاع نفسها، فلا تظهر بينهما قفزة. */
internal val Dawn = Color(0xff04171d)
/** ما يُنتظر حتى تظهر أول لقطة؛ بعده يُرسم الشعار وحده دون الرمل. */
private const val PATIENCE_MS = 1700L

/** الشعار يتشكل من الرمل، كاملًا عند كل فتح. وفي أول مرة يليه اختيار الهدف. */
@Composable
fun Opening(opening: Boolean, welcome: Boolean, done: () -> Unit, begin: () -> Unit) {
    val goal = welcome && !opening
    var asked by remember { mutableStateOf(goal) }
    if (goal) asked = true
    Crossfade(asked, animationSpec = tween(420), label = "opening") { if (it) Welcome(begin) else Film(opening, done) }
}

/** The drawing itself, whole at every opening. A device whose graphics card fails still sees the mark forming, without the sand. */
@Composable
private fun Film(playing: Boolean, done: () -> Unit) {
    val context = LocalContext.current
    val doneNow by rememberUpdatedState(done)
    val clock = remember { OpeningClock() }
    var plain by remember { mutableStateOf(Build.FINGERPRINT == "robolectric") }
    var shown by remember { mutableStateOf(false) }
    var over by remember { mutableStateOf(false) }
    val time = remember { mutableFloatStateOf(0f) }
    // the night is laid over the sand's surface for the last moments: what fades away is then one ordinary picture
    val end = remember { Animatable(0f) }
    val night = remember { runCatching { context.assets.open("opening/night.webp").use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inScaled = false }) } }.getOrNull() }
    val mark = remember { OpeningMark(context.assets.open("opening/word.path").bufferedReader().use { it.readText() }, night) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(playing) {
        if (!playing) return@LaunchedEffect
        val asked = System.nanoTime()
        var first = 0L
        while (!over) {
            val frame = withFrameNanos { it }
            if (first == 0L) first = frame
            val ms = when {
                plain -> (frame - first) / 1_000_000 // the frames' own clock
                shown -> (System.nanoTime() - clock.began) / 1_000_000
                else -> { if ((System.nanoTime() - asked) / 1_000_000 > PATIENCE_MS) { plain = true; first = frame - 900_000_000 }; 0 }
            }
            time.floatValue = ms / 1000f * PACE
            if (ms > FILM_MS - 420 && end.targetValue == 0f) scope.launch { end.animateTo(1f, tween(300, easing = LinearEasing)) }
            if (ms > FILM_MS && !over) { over = true; doneNow() }
        }
    }
    BoxWithConstraints(Modifier.fillMaxSize().background(Dawn).clipToBounds()
        .pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent().changes.forEach { it.consume() } } }
        .semantics { contentDescription = "وقتي ثمين"; testTag = "opening" }) {
        val w = constraints.maxWidth.toFloat()
        val h = constraints.maxHeight.toFloat()
        LaunchedEffect(w, h) { withContext(Dispatchers.Default) { mark.prepare(w, h) } }
        if (night == null) plain = true
        val covered by remember { derivedStateOf { end.value >= 1f } }
        if (!plain && !covered && night != null) AndroidView({ SandView(it, clock, mark, night, { shown = true }, { plain = true }) }, Modifier.fillMaxSize(), onRelease = { it.onPause() })
        Canvas(Modifier.fillMaxSize()) {
            val t = time.floatValue
            if (!shown && !plain) drawRect(Dawn) // an empty surface is black, and black never shows
            drawIntoCanvas { k ->
                val dark = if (plain) (t / 1.4f).coerceIn(0f, 1f) else end.value
                if (dark > 0f) mark.night(k.nativeCanvas, size.width, size.height, dark)
                mark.draw(k.nativeCanvas, size.width, size.height, t)
            }
        }
    }
}

/** أول مرة فقط: كم يريد أن يقرأ كل يوم؟ */
@Composable
private fun Welcome(begin: () -> Unit) {
    val store = lib
    val motion = ValueAnimator.areAnimatorsEnabled()
    val glass = myGlass()
    var goal by rememberSaveable { mutableIntStateOf(20) }
    val preview by animateFloatAsState(goal / 120f, tween(330), label = "goal")
    val stream = seconds(motion)
    Box(Modifier.fillMaxSize().openingSky(store.sky)) {
        BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
            val layout = OpeningLayout(maxWidth.value, maxHeight.value, LocalDensity.current.fontScale, 1f)
            val height = maxHeight
            Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).heightIn(min = height)) {
                Column(Modifier.align(Alignment.TopCenter).absoluteOffset(x = layout.shift.dp).padding(top = layout.top.dp),
                    horizontalAlignment = Alignment.CenterHorizontally) {
                    Canvas(Modifier.size(layout.side.dp).openBook { 1f }) {
                        inset(0f, 0f, 0f, size.width * .22f) {
                            hourglass(glass, preview, stream.value, motion, glow = .67f, fall = Fall({ 1f }, { 0f }))
                        }
                    }
                    Spacer(Modifier.height(layout.gap.dp))
                    Image(painterResource(R.drawable.wordmark), null, Modifier.width(layout.word.dp))
                }
                Column(Modifier.align(Alignment.TopCenter).absoluteOffset(x = -layout.shift.dp).width(layout.controlsWidth.dp)
                    .padding(top = layout.controlsTop.dp, bottom = 12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Txt("كم من الوقت تريد أن تقرأ كل يوم؟", 17, Color.White, center = true)
                    Spacer(Modifier.height(5.dp))
                    Head(minutesSaid(goal), 32, P.honey, center = true, tall = 1.4f)
                    Slide(goal.toFloat(), 5f..120f, night = true, label = "هدف القراءة اليومي بالدقائق") { goal = (it / 5).roundToInt() * 5 }
                    Row(fill, Arrangement.SpaceBetween) {
                        Txt("٥ دقائق", 13, Color.White.copy(.83f))
                        Txt("ساعتان", 13, Color.White.copy(.83f))
                    }
                    Spacer(Modifier.height(20.dp))
                    Big("ابدأ", kind = 2) { store.set("goal", goal); store.set("hello", true); store.set("ladder", true); begin() }
                    Txt("يمكنك تغيير هدفك في أي وقت", 13, Color.White.copy(.8f), mod = Modifier.padding(top = 9.dp), center = true)
                }
            }
        }
    }
}
