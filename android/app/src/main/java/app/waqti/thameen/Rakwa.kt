package app.waqti.thameen

import android.content.*
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.pager.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import org.json.JSONObject
import java.time.*

// ركوة ومحبرة: المقهى والمكتبة التي انطلقت منها المبادرة.
// الحقائق كلها في rakwa.json. نسخة الخادم تحلّ محلها إن وصلت، فيتغيّر الموعد أو عدد الكتب بلا إصدار جديد.

class Corner(val photo: String, val title: String, val line: String)

class Place(private val j: JSONObject) {
    val v = j.optInt("v")
    val line: String = j.getString("line")
    val about: String = j.getString("about")
    val since = j.optInt("since")
    /** العدد إن عُرف. الصفر: «آلاف». */
    val books = j.optInt("books")
    val women = j.optInt("women")
    val womenLine: String = j.optString("womenLine")
    val note: String = j.optString("note")
    /** إغلاق طارئ، يُكتب سببه ويظهر مكان الموعد. */
    val closed: String = j.optString("closed")
    val city: String = j.getString("city")
    val place: String = j.getString("place")
    val plus: String = j.optString("plus")
    val map: String = j.getString("map")
    val phone: String = j.getString("phone")
    val facebook: String = j.optString("facebook")
    val instagram: String = j.optString("instagram")
    val film: String = j.optString("film")
    val corners = j.getJSONArray("photos").let { a -> (0 until a.length()).map { i -> a.getJSONArray(i).let { Corner(it.getString(0), it.getString(1), it.getString(2)) } } }
    /** من الاثنين (١) إلى الأحد (٧): دقيقة الفتح ودقيقة الإغلاق. */
    val hours = j.getJSONObject("hours").let { h -> (1..7).mapNotNull { d -> h.optJSONArray(d.toString())?.let { d to (it.getInt(0) to it.getInt(1)) } }.toMap() }
}

enum class Door { OPEN, SHUT, WOMEN, CLOSED }
class DoorState(val door: Door, val text: String)

private val weekNames = listOf("الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت", "الأحد")
private val weekOrder = listOf(6, 7, 1, 2, 3, 4, 5)

/** ٨١٠ ← «١:٣٠ ظهرًا»، و١٤٤٠ ← «١٢ ليلًا». */
fun hourSaid(minute: Int): String {
    val m = minute % 1440
    val h = m / 60
    val part = when { h == 0 -> "ليلًا"; h < 12 -> "صباحًا"; h < 15 -> "ظهرًا"; h < 17 -> "عصرًا"; h < 21 -> "مساءً"; else -> "ليلًا" }
    return ar((h + 11) % 12 + 1) + (if (m % 60 > 0) ":" + ar((m % 60).toString().padStart(2, '0')) else "") + " " + part
}

/** «السبت إلى الثلاثاء، والخميس». */
fun daysSaid(days: Collection<Int>): String {
    val runs = mutableListOf<MutableList<Int>>()
    weekOrder.forEachIndexed { i, d -> if (d in days) { if (i > 0 && weekOrder[i - 1] in days) runs.last().add(d) else runs.add(mutableListOf(d)) } }
    return runs.joinToString("، و") { r -> val a = weekNames[r.first() - 1]; val b = weekNames[r.last() - 1]; when (r.size) { 1 -> a; 2 -> "$a و$b"; else -> "$a إلى $b" } }
}

/** أيام لها الموعد نفسه في سطر واحد، بترتيب الأسبوع. */
fun timetable(p: Place): List<Pair<List<Int>, String>> {
    val rows = LinkedHashMap<Pair<Int, Int>, MutableList<Int>>()
    weekOrder.forEach { d -> if (d != p.women) p.hours[d]?.let { rows.getOrPut(it) { mutableListOf() }.add(d) } }
    return rows.map { (t, days) -> days.toList() to "من ${hourSaid(t.first)} إلى ${hourSaid(t.second)}" } + if (p.women in 1..7) listOf(listOf(p.women) to p.womenLine) else emptyList()
}

/** حالها الآن بتوقيت إربد، أينما كان القارئ. */
fun doorOf(p: Place, now: ZonedDateTime): DoorState {
    if (p.closed.isNotBlank()) return DoorState(Door.CLOSED, p.closed)
    val t = now.withZoneSameInstant(ZoneId.of("Asia/Amman"))
    val day = t.dayOfWeek.value
    val minute = t.hour * 60 + t.minute
    if (day == p.women) return DoorState(Door.WOMEN, "اليوم للنساء")
    val today = p.hours[day]
    if (today != null && minute >= today.first && minute < today.second) return DoorState(Door.OPEN, "مفتوح الآن، حتى " + hourSaid(today.second))
    if (today != null && minute < today.first) return DoorState(Door.SHUT, "مغلق الآن، يفتح " + hourSaid(today.first))
    for (k in 1..7) {
        val d = (day - 1 + k) % 7 + 1
        val name = if (k == 1) "غدًا" else weekNames[d - 1]
        if (d == p.women && k == 1) return DoorState(Door.SHUT, "مغلق الآن، وغدًا للنساء")
        p.hours[d]?.let { return DoorState(Door.SHUT, "مغلق الآن، يفتح $name " + hourSaid(it.first)) }
    }
    return DoorState(Door.SHUT, "مغلق الآن")
}

object Rakwa {
    private const val FRESH = 6 * 3600_000L
    var place by mutableStateOf<Place?>(null)
        private set
    private var asked = 0L
    private var own = 0

    private fun read(text: String?) = text?.let { runCatching { Place(JSONObject(it)) }.getOrNull() }

    /** ما في التطبيق فورًا، ثم ما حُفظ من الخادم، ثم يُسأل الخادم مرة كل ست ساعات. */
    suspend fun load(c: Context) {
        val prefs = c.getSharedPreferences("rakwa", 0)
        if (place == null) place = withContext(Dispatchers.IO) {
            val mine = read(c.assets.open("rakwa.json").bufferedReader().use { it.readText() })
            own = mine?.v ?: 0
            read(prefs.getString("data", null))?.takeIf { it.v >= own } ?: mine
        }
        val now = System.currentTimeMillis()
        if (now - maxOf(asked, prefs.getLong("at", 0)) < FRESH) return
        asked = now
        val got = try { request("rakwa").toString() } catch (e: CancellationException) { throw e } catch (_: Exception) { return }
        val next = read(got)?.takeIf { it.v >= own } ?: return
        prefs.edit().putString("data", got).putLong("at", now).apply()
        place = next
    }

    private val kept = object : LinkedHashMap<String, ImageBitmap>(12, .75f, true) { override fun removeEldestEntry(e: MutableMap.MutableEntry<String, ImageBitmap>) = size > 12 }
    fun seen(name: String, small: Boolean) = synchronized(kept) { kept["$name$small"] }
    fun picture(c: Context, name: String, small: Boolean): ImageBitmap? = seen(name, small) ?: runCatching {
        c.assets.open("rakwa/$name").use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inScaled = false; inSampleSize = if (small) 2 else 1 }) }?.asImageBitmap()
    }.getOrNull()?.also { synchronized(kept) { kept["$name$small"] = it } }
}

@Composable
fun rememberPlace(): Place? {
    val c = LocalContext.current.applicationContext
    LaunchedEffect(Unit) { Rakwa.load(c) }
    return Rakwa.place
}

/** تُراجَع كل نصف دقيقة ما دامت على الشاشة. */
@Composable
fun rememberDoor(p: Place): DoorState = produceState(doorOf(p, ZonedDateTime.now()), p) { while (true) { value = doorOf(p, ZonedDateTime.now()); delay(30_000) } }.value

@Composable
fun Photo(name: String, mod: Modifier, small: Boolean = false, scale: ContentScale = ContentScale.Crop, title: String? = null) {
    val c = LocalContext.current.applicationContext
    val file = "$name.webp"
    val image by produceState(Rakwa.seen(file, small), file) { if (value == null) value = withContext(Dispatchers.IO) { Rakwa.picture(c, file, small) } }
    val seen by animateFloatAsState(if (image != null) 1f else 0f, tween(260), label = "photo")
    Box(mod.background(P.deep)) { image?.let { Image(it, title, Modifier.matchParentSize().graphicsLayer { alpha = seen }, contentScale = scale) } }
}

/** الشعار كما هو: الركوة والكتب، ثم الاسم. على الصورة أبيض وذهبي، وعلى الورق لوناه. */
@Composable
fun RakwaLogo(height: Dp, mod: Modifier = Modifier, bright: Boolean = P.dark) {
    val c = LocalContext.current.applicationContext
    val mark = remember { Rakwa.picture(c, "rakwa_mark.png", false) }
    val word = remember { Rakwa.picture(c, "rakwa_word.png", false) }
    Row(mod.clearAndSetSemantics { contentDescription = "ركوة ومحبرة" }, Arrangement.spacedBy(height * .245f), Alignment.CenterVertically) {
        mark?.let { Image(it, null, Modifier.height(height), colorFilter = ColorFilter.tint(if (bright) P.honey else Color(0xff8C7A66))) }
        word?.let { Image(it, null, Modifier.height(height), colorFilter = ColorFilter.tint(if (bright) Color.White else Color(0xff053B4F))) }
    }
}

@Composable
fun DoorPill(d: DoorState, onPhoto: Boolean = false) {
    val dot = when (d.door) { Door.OPEN -> if (onPhoto || P.dark) Color(0xff8FE3D6) else P.aqua; Door.WOMEN -> P.gold; else -> if (onPhoto) Color.White.copy(.6f) else P.muted }
    Row(Modifier.background(if (onPhoto) P.night.copy(.62f) else if (d.door == Door.WOMEN) P.cream else P.soft, CircleShape).padding(horizontal = 13.dp, vertical = 6.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Box(Modifier.size(8.dp).background(dot, CircleShape))
        Txt(d.text, 13, if (onPhoto) Color.White else P.ink, true, lines = 2, tall = 1.45f)
    }
}

/** بطاقتها في «اليوم»: صورة القاعة، والشعار، وهل هي مفتوحة الآن. */
@Composable
fun RakwaCard() {
    val n = nav
    val p = rememberPlace() ?: return
    val door = rememberDoor(p)
    Box(fill.height(188.dp).press { n.open("rakwa") }.clip(RoundedCornerShape(24.dp)).semantics(true) { contentDescription = "ركوة ومحبرة، ${p.line}، ${door.text}" }) {
        Photo("hall", Modifier.matchParentSize(), true)
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(0f to P.night.copy(.10f), .42f to P.night.copy(.30f), 1f to P.night.copy(.92f))))
        Box(Modifier.align(Alignment.TopStart).padding(13.dp)) { DoorPill(door, true) }
        Row(fill.align(Alignment.BottomStart).padding(horizontal = 17.dp, vertical = 15.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(8.dp)) {
                RakwaLogo(32.dp, bright = true)
                Txt(p.line + "، " + "منها انطلقت المبادرة", 13, Color.White.copy(.9f), lines = 2)
            }
            Box(Modifier.size(38.dp).background(goldLeaf, CircleShape), Alignment.Center) { Icon(I.ChevronLeft, null, Modifier.size(18.dp), Color(0xff3A2903)) }
        }
    }
}

private fun Context.go(address: String): Boolean = try { startActivity(Intent(if (address.startsWith("tel:")) Intent.ACTION_DIAL else Intent.ACTION_VIEW, Uri.parse(address))); true } catch (_: ActivityNotFoundException) { false }

/** الصفحة: القاعة أولًا، ثم حالها الآن، وأرجاؤها، ومواعيدها، والطريق إليها. */
@Composable
fun RakwaPage() {
    val p = rememberPlace()
    if (p == null) { Page("ركوة ومحبرة") { Wait("لحظة واحدة") }; return }
    val s = lib
    val ctx = LocalContext.current
    val door = rememberDoor(p)
    val scroll = rememberScrollState()
    val far = with(LocalDensity.current) { 230.dp.roundToPx() }
    val clip = LocalClipboardManager.current
    var shown by rememberSaveable { mutableIntStateOf(-1) }
    fun go(address: String) { if (!ctx.go(address)) s.notice = "لا تطبيق على هاتفك يفتح هذا" }
    Strip { scroll.value > far }
    Box(Modifier.fillMaxSize().background(P.bg)) {
        Column(Modifier.fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
            Front(p, { scroll.value }, { shown = 0 }) {
                val text = "ركوة ومحبرة، ${p.line}\n${p.place}\n${p.map}"
                ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
            }
            Column(Modifier.widthIn(max = 720.dp).fillMaxWidth().padding(horizontal = 22.dp), Arrangement.spacedBy(16.dp)) {
                DoorPill(door)
                Txt(p.about, 16, tall = 1.85f)
                Row(fill, Arrangement.spacedBy(9.dp)) {
                    Big("الطريق إليها", I.MapPin, Modifier.weight(1.5f)) { go(p.map) }
                    Big("اتصل", I.Phone, Modifier.weight(1f), 1) { go("tel:" + p.phone) }
                }
                Row(fill.background(P.cream, RoundedCornerShape(24.dp)).padding(horizontal = 10.dp, vertical = 15.dp).height(IntrinsicSize.Min), verticalAlignment = Alignment.CenterVertically) {
                    Known(if (p.books > 0) many(p.books) else "آلاف", if (p.books > 0) unit(p.books, "كتب", "كتابًا", "كتاب") + " على رفوفها" else "العناوين على رفوفها", Modifier.weight(1.15f))
                    Box(Modifier.width(1.dp).fillMaxHeight(.7f).background(P.line))
                    Known(ar(p.since), "عام الافتتاح", Modifier.weight(1f))
                    Box(Modifier.width(1.dp).fillMaxHeight(.7f).background(P.line))
                    Known("كل يوم", "تستقبل زوّارها", Modifier.weight(1f))
                }
            }
            BoxWithConstraints(fill.padding(top = 26.dp)) {
                val edge = ((maxWidth - 720.dp) / 2).coerceAtLeast(0.dp) + 22.dp
                Column(fill, Arrangement.spacedBy(13.dp)) {
                    Box(Modifier.padding(horizontal = edge)) { Section("في أرجائها") }
                    LazyRow(fill, contentPadding = PaddingValues(horizontal = edge), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        itemsIndexed(p.corners, key = { _, c -> c.photo }) { i, c -> CornerCard(c) { shown = i } }
                    }
                }
            }
            Column(Modifier.widthIn(max = 720.dp).fillMaxWidth().padding(horizontal = 22.dp).padding(top = 26.dp), Arrangement.spacedBy(13.dp)) {
                Section("المواعيد")
                Timetable(p)
                Spacer(Modifier.height(2.dp))
                Section("الموقع")
                Column(fill.clip(RoundedCornerShape(24.dp)).background(P.card)) {
                    Row(fill.padding(14.dp), Arrangement.spacedBy(15.dp), Alignment.CenterVertically) {
                        Photo("counter", Modifier.size(104.dp, 92.dp).clip(RoundedCornerShape(16.dp)).press { shown = p.corners.indexOfFirst { it.photo == "counter" } }, true, title = "مدخل ركوة ومحبرة")
                        Column(Modifier.weight(1f)) {
                            Head(p.city, 19)
                            Txt(p.place, 15, P.ink, tall = 1.65f)
                            if (p.plus.isNotBlank()) Txt("رمزها في الخرائط \u2066${p.plus}\u2069", 12, P.muted)
                        }
                    }
                    Row(fill.padding(start = 14.dp, end = 14.dp, bottom = 14.dp), Arrangement.spacedBy(9.dp)) {
                        Big("افتح الخريطة", I.MapPin, Modifier.weight(1.2f)) { go(p.map) }
                        Big("انسخ العنوان", I.ContentCopy, Modifier.weight(1.1f), 1) { clip.setText(AnnotatedString("ركوة ومحبرة، ${p.city}، ${p.place}\n${p.map}")); s.notice = "نُسخ العنوان" }
                    }
                }
                Spacer(Modifier.height(2.dp))
                Section("قارئ ركوة")
                Column(fill.background(P.cream, RoundedCornerShape(24.dp)).padding(18.dp), Arrangement.spacedBy(9.dp)) {
                    Head("كتاب يُختم في جلسة", 19)
                    Txt("يجتمع القرّاء في المقهى يومًا على كتاب واحد، ولا يقومون حتى يختموه. وللنساء لقاء «قارئة ركوة».", 15, tall = 1.75f)
                    Txt("تُعلن اللقاءات في قناة المبادرة", 14, P.amber, true, Modifier.press { go(CHANNEL) }.padding(vertical = 5.dp))
                }
                Spacer(Modifier.height(2.dp))
                Group {
                    Line(I.Chat, "راسلها على واتساب") { go("https://wa.me/" + p.phone.filter { it.isDigit() }) }
                    if (p.film.isNotBlank()) Line(I.PlayCircle, "فيلم الافتتاح", "دقيقة") { go(p.film) }
                    if (p.facebook.isNotBlank()) Line(I.Facebook, "صفحتها على فيسبوك") { go(p.facebook) }
                    if (p.instagram.isNotBlank()) Line(I.Instagram, "صفحتها على إنستغرام", last = true) { go(p.instagram) }
                }
            }
            Spacer(Modifier.navigationBarsPadding().height(30.dp))
        }
        AnimatedVisibility(shown >= 0, enter = fadeIn(tween(240)), exit = fadeOut(tween(200))) {
            var from by remember { mutableIntStateOf(shown.coerceAtLeast(0)) }
            if (shown >= 0) from = shown
            Album(p.corners, from) { shown = -1 }
        }
    }
}

/** صورة القاعة خلف شريط الحالة، والشعار في أسفلها، ثم حافة الورقة. */
@Composable
private fun Front(p: Place, scrolled: () -> Int, look: () -> Unit, share: () -> Unit) {
    val n = nav
    Box(fill.height(348.dp).clipToBounds()) {
        Photo("hall", Modifier.matchParentSize().graphicsLayer { translationY = scrolled() * .38f }.press(act = look), title = "قاعة الكتب في ركوة ومحبرة")
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(0f to P.night.copy(.72f), .24f to P.night.copy(.12f), .50f to P.night.copy(.10f), .84f to P.night.copy(.86f), 1f to P.night.copy(.92f))))
        Row(fill.statusBarsPadding().padding(horizontal = 20.dp, vertical = 8.dp), Arrangement.SpaceBetween) {
            Round(I.ArrowForward, "رجوع", Color.White, P.night.copy(.55f)) { n.back() }
            Round(I.Share, "شارك مكانها", Color.White, P.night.copy(.55f), act = share)
        }
        Column(Modifier.align(Alignment.BottomCenter).widthIn(max = 720.dp).fillMaxWidth().padding(horizontal = 22.dp).padding(bottom = 48.dp), Arrangement.spacedBy(10.dp)) {
            RakwaLogo(46.dp, bright = true)
            Txt(p.line, 15, Color.White.copy(.92f), mod = Modifier.semantics { heading() })
        }
        Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(29.dp).background(P.bg, RoundedCornerShape(topStart = 29.dp, topEnd = 29.dp)))
    }
}

/** حقيقة واحدة: الرقم بخط Plex، فخط العناوين بلا فاصلة آلاف. */
@Composable
private fun Known(value: String, label: String, mod: Modifier) = Column(mod.semantics(true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
    if ('٬' in value) Txt(value, 18, P.ink, true, lines = 1, tall = 1.55f) else Head(value, 20, lines = 1, tall = 1.4f)
    Txt(label, 12, P.muted, lines = 2, center = true, tall = 1.5f)
}

@Composable
private fun CornerCard(c: Corner, act: () -> Unit) {
    Box(Modifier.size(248.dp, 176.dp).press(act = act).clip(RoundedCornerShape(22.dp)).semantics(true) { contentDescription = "${c.title}، ${c.line}" }) {
        Photo(c.photo, Modifier.matchParentSize(), true)
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(.40f to Color.Transparent, 1f to P.night.copy(.93f))))
        Column(Modifier.align(Alignment.BottomStart).padding(horizontal = 15.dp, vertical = 12.dp)) {
            Head(c.title, 18, Color.White, lines = 1)
            Txt(c.line, 13, Color.White.copy(.88f), lines = 2, tall = 1.5f)
        }
    }
}

/** يوم القارئ مُضاء بين سائر الأيام. */
@Composable
private fun Timetable(p: Place) {
    val today = remember { ZonedDateTime.now(ZoneId.of("Asia/Amman")).dayOfWeek.value }
    Column(fill.clip(RoundedCornerShape(24.dp)).background(P.card).padding(8.dp), Arrangement.spacedBy(2.dp)) {
        timetable(p).forEach { (days, time) ->
            val now = today in days
            Row(fill.background(if (now) P.cream else Color.Transparent, RoundedCornerShape(17.dp)).padding(horizontal = 13.dp, vertical = 11.dp).semantics(true) {}, Arrangement.spacedBy(13.dp), Alignment.CenterVertically) {
                Icon(if (days == listOf(p.women)) I.Users else I.Schedule, null, Modifier.size(20.dp), if (now) P.amber else P.link)
                Column(Modifier.weight(1f)) {
                    Txt(daysSaid(days), 15, P.ink, true, tall = 1.5f)
                    Txt(time, 14, P.muted, tall = 1.55f)
                }
                if (now) Box(Modifier.background(goldLeaf, CircleShape).padding(horizontal = 11.dp, vertical = 3.dp)) { Txt("اليوم", 12, Color(0xff3A2903), true, lines = 1) }
            }
        }
        if (p.note.isNotBlank()) Txt(p.note, 13, P.muted, mod = Modifier.padding(horizontal = 13.dp, vertical = 7.dp))
    }
}

/** الصور كاملة: تُقلَّب بالإصبع، ويغلقها الرجوع. */
@Composable
private fun Album(corners: List<Corner>, from: Int, close: () -> Unit) {
    BackHandler(onBack = close)
    val pager = rememberPagerState(from) { corners.size }
    Box(Modifier.fillMaxSize().background(Color(0xff020D10))) {
        HorizontalPager(pager, Modifier.fillMaxSize(), key = { corners[it].photo }) { i ->
            Box(Modifier.fillMaxSize(), Alignment.Center) { Photo(corners[i].photo, fill.aspectRatio(16f / 9f), title = corners[i].title) }
        }
        Row(fill.statusBarsPadding().padding(horizontal = 20.dp, vertical = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Round(I.Close, "أغلق الصور", Color.White, Color.White.copy(.14f), act = close)
            Txt("${ar(pager.currentPage + 1)} من ${ar(corners.size)}", 14, Color.White.copy(.86f))
        }
        Column(fill.align(Alignment.BottomCenter).navigationBarsPadding().padding(horizontal = 26.dp).padding(bottom = 34.dp), Arrangement.spacedBy(3.dp), Alignment.CenterHorizontally) {
            val c = corners[pager.currentPage.coerceIn(corners.indices)]
            Head(c.title, 21, Color.White, center = true)
            Txt(c.line, 15, Color.White.copy(.86f), center = true)
            Spacer(Modifier.height(12.dp))
            Dots(corners.size, pager.currentPage)
        }
    }
}

/** أين نحن بين صفحات قليلة. */
@Composable
fun Dots(count: Int, at: Int, mod: Modifier = Modifier) = Row(mod.clearAndSetSemantics { }, Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
    repeat(count) { i ->
        val w by animateDpAsState(if (i == at) 22.dp else 7.dp, tween(260), label = "dot")
        Box(Modifier.size(w, 7.dp).background(if (i == at) P.honey else Color.White.copy(.34f), CircleShape))
    }
}
