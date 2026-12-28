package app.waqti.thameen

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*
import org.json.JSONObject

// ميول القارئ: ما أجاب به في أول فتح أو بعد دخوله، والكتب التي تُقترح عليه منه. الحساب نفسه في الآيفون (Taste.swift).

/** ما يحب ([likes] من [halls])، وأي قارئ هو (١ يبدأ، ٢ يقرأ أحيانًا، ٣ القراءة عادته)، وأي كتاب يناسبه (١ يُختم في أيام، ٢ يصحبه أسابيع). الصفر: لم يقل. */
class Taste(val likes: Set<Int> = emptySet(), val reader: Int = 0, val span: Int = 0) {
    val told get() = likes.isNotEmpty() || reader > 0 || span > 0

    companion object {
        fun of(j: JSONObject) = Taste(
            j.optString("taste-likes").split(',').mapNotNull { it.toIntOrNull() }.filter { it in 0..7 }.toSet(),
            j.optInt("taste-reader").coerceIn(0, 3), j.optInt("taste-span").coerceIn(0, 2)
        )
    }
}

private val byLevel = listOf(intArrayOf(0, 0, 0), intArrayOf(0, 4, 9), intArrayOf(1, 0, 4), intArrayOf(3, 1, 0))
private val byLength = listOf(intArrayOf(0, 0, 0), intArrayOf(0, 3, 8), intArrayOf(5, 1, 0))
/** بُعد الكتاب عمّا قاله القارئ. الصفر يوافقه تمامًا، وما بلغ [FAR] لا يناسبه. */
fun away(level: Int, minutes: Int, t: Taste) = byLevel[t.reader][level - 1] + byLength[t.span][lengthClass(minutes) - 1]
private const val FAR = 8

/** رقم من صفر إلى ٩٩٩ يخلط ما تساوى من الكتب، ويتبدّل مع [turn] فتتجدد المقترحات. */
fun mix(id: Int, turn: Int): Int {
    var x = (id * 73856093L + turn * 19349663L) and 0x7fffffffL
    x = ((x xor (x shr 13)) * 1274126177L) and 0x7fffffffL
    return ((x xor (x shr 16)) % 1000).toInt()
}

/** المقترحات: ما ناسب القارئ من كل مجال يحبه، واحد من كل مجال ثم ثانٍ، ثم المناسب من غيرها، ثم ما بقي من مجالاته. */
fun suggest(all: List<Choice>, t: Taste, turn: Int, count: Int, minutes: (Choice) -> Int): List<Choice> {
    val far = all.associate { it.id to away(it.level, minutes(it), t) }
    val order = compareBy<Choice>({ far.getValue(it.id) * 1000 + mix(it.id, turn) * 2 }, { it.id })
    fun woven(list: List<Choice>): List<Choice> {
        val rows = list.groupBy { it.hall }.values.map { it.sortedWith(order) }
        return (0 until (rows.maxOfOrNull { it.size } ?: 0)).flatMap { i -> rows.mapNotNull { it.getOrNull(i) }.sortedWith(order) }
    }
    val (mine, rest) = all.partition { t.likes.isEmpty() || it.hall in t.likes }
    val (near, hard) = mine.partition { far.getValue(it.id) < FAR }
    return (woven(near) + woven(rest.filter { far.getValue(it.id) < FAR }) + woven(hard)).take(count)
}

/** مجال كما يُسأل عنه القارئ، بكلام أقرب من أسماء أقسام المكتبة. الترتيب ترتيب [halls]. */
class Liking(val title: String, val line: String, val icon: ImageVector)
val likings by lazy {
    listOf(
        Liking("القرآن", "تفسيره وعلومه", I.AutoStories), Liking("الحديث", "كلام النبي ﷺ وشروحه", I.FormatQuote),
        Liking("السيرة والتاريخ", "سِيَر الناس وأخبارهم", I.Explore), Liking("تزكية النفس", "ما يليّن القلب ويهذّبه", I.Plant),
        Liking("الأدب واللغة", "قصص وحِكَم وشعر", I.Feather), Liking("الفقه", "أحكام العبادة والحياة", I.Compare),
        Liking("العقيدة", "أصول الإيمان", I.Verified), Liking("فكر ومعارف", "حضارة وعلوم ورحلات", I.Public)
    )
}
val readers = listOf("أبدأ الآن" to "كتب سهلة قريبة العبارة", "أقرأ بين حين وآخر" to "كتب واضحة من القديم والحديث", "القراءة عادتي" to "ومعها أمهات الكتب")

/** من أين جاءت المقترحات. */
fun tasteSaid(t: Taste): String {
    val names = t.likes.sorted().map { likings[it].title }
    return when {
        names.size == likings.size -> "اخترناها من كل المجالات"
        names.size > 3 -> "اخترناها من ${ar(names.size)} مجالات تحبها"
        names.isNotEmpty() -> "اخترناها من " + names.joinToString("، و")
        t.reader > 0 -> listOf("كتب سهلة تبدأ بها", "كتب واضحة من القديم والحديث", "كتب متينة لمن اعتاد القراءة")[t.reader - 1]
        else -> if (t.span == 1) "كتب تُختم في أيام" else "كتب تصحبك أسابيع"
    }
}

@Composable
fun rememberSuggestions(count: Int = 8): List<Pair<Choice, Book>> {
    val s = lib
    val all = rememberChoices()
    return remember(all, s.ready, s.day, s.data) {
        if (!s.ready) emptyList() else {
            val books = all.mapNotNull { c -> Shamela.book(c.id)?.takeIf { !s.done(it) && s.progress(it) == 0f }?.let { c to it } }.toMap()
            // تتجدد كل ثلاثة أيام، فلا تتبدّل قبل أن يختار القارئ منها
            suggest(books.keys.toList(), s.taste, (s.day.toEpochDay() / 3).toInt(), count) { bookMinutes(books.getValue(it).length) }.map { it to books.getValue(it) }
        }
    }
}

/** «كتب تناسبك» في الصفحة الأولى. ومن لم يُسأل بعدُ رأى مكانها دعوة قصيرة، إلا القارئ الجديد [first] فله «من أين تبدأ؟». */
@Composable
fun ForYou(first: Boolean) {
    val s = lib
    val n = nav
    if (!s.ready) return
    if (!s.taste.told) { if (!first) TasteLine(); return }
    val list = rememberSuggestions()
    if (list.isEmpty()) return
    Column(fill, Arrangement.spacedBy(12.dp)) {
        Column {
            Section("كتب تناسبك", "غيّر ميولك") { n.open("tastes") }
            Txt(tasteSaid(s.taste), 13, P.muted)
        }
        if (first) FirstBook(list[0].second, list[0].first.line)
        val high = (138 * LocalDensity.current.fontScale.coerceIn(1f, 1.5f)).dp
        Row(Modifier.layoutWide().horizontalScroll(rememberScrollState()).padding(horizontal = 22.dp), Arrangement.spacedBy(12.dp)) {
            list.drop(if (first) 1 else 0).forEach { (c, b) -> Suggested(c, b, high) }
            Column(
                Modifier.size(118.dp, high).press { n.open("choose") }.clip(round).border(1.dp, P.line, round).padding(12.dp).semantics(true) {},
                Arrangement.spacedBy(9.dp, Alignment.CenterVertically), Alignment.CenterHorizontally
            ) {
                Icon(I.Casino, null, Modifier.size(24.dp), P.link)
                Txt("اختر لي كتابًا", 13, P.link, true, center = true, tall = 1.45f)
            }
        }
    }
}

@Composable
private fun Suggested(c: Choice, b: Book, high: Dp) {
    val s = lib
    val n = nav
    Row(Modifier.size(278.dp, high).press { n.open("book", b) }.clip(round).background(P.card).padding(13.dp).semantics(true) {}, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Binding(b, Modifier.width(72.dp))
        Column(Modifier.weight(1f).fillMaxHeight(), Arrangement.spacedBy(2.dp)) {
            Head(b.title.substringBefore(" - ").substringBefore(" = "), 16, lines = 2, tall = 1.38f)
            Txt(c.line, 13, P.muted, lines = 2, tall = 1.5f)
            Spacer(Modifier.weight(1f))
            Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(I.HourglassTop, null, Modifier.size(13.dp), P.amber)
                Txt("تختمه في " + daysWord(daysAt(bookMinutes(b.length), s.goal)).bent(), 12, P.amber, true, lines = 1)
            }
        }
    }
}

@Composable
fun TasteLine() { val n = nav; ChooseLine("ماذا تحب أن تقرأ؟", "سؤالان قصيران، ثم كتب تناسبك هنا") { n.open("tastes") } }
