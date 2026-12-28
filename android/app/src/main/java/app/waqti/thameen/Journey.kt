package app.waqti.thameen

import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*

class Medal(val title: String, val line: String, val icon: ImageVector, val have: Int, val need: Int)

fun medals(s: Library): List<Medal> {
    val halls = (halls.indices).count { i -> halls[i].cats.any { s.int("cat-$it") > 0 } }
    val ages = (1..15).count { s.int("cen-$it") > 0 }
    return listOf(
        Medal("أول حبّة", "اقرأ دقيقة واحدة", I.HourglassTop, s.allMinutes, 1),
        Medal("ساعة كاملة", "ستون دقيقة من القراءة", I.Schedule, s.allMinutes, 60),
        Medal("عشر ساعات", "٦٠٠ دقيقة بين الكتب", I.AvTimer, s.allMinutes, 600),
        Medal("مئة ساعة", "قدر ما يُتقن به علم", I.WorkspacePremium, s.allMinutes, 6000),
        Medal("ثلاثة أيام", "تتابع ثلاثة أيام", I.LocalFireDepartment, s.longestStreak, 3),
        Medal("أسبوع لا ينقطع", "تتابع سبعة أيام", I.Whatshot, s.longestStreak, 7),
        Medal("أربعون يومًا", "صارت القراءة عادة", I.Verified, s.longestStreak, 40),
        Medal("سنة قارئة", "تتابع ٣٦٥ يومًا", I.EmojiEvents, s.longestStreak, 365),
        Medal("أول ختمة", "اختم كتابًا كاملًا", I.TaskAlt, s.finished, 1),
        Medal("رفّ صغير", "اختم خمسة كتب", I.AutoStories, s.finished, 5),
        Medal("خزانة كتب", "اختم عشرين كتابًا", I.LocalLibrary, s.finished, 20),
        Medal("مئة صفحة", "اقرأ مئة صفحة", I.MenuBook, s.allPages, 100),
        Medal("ألف صفحة", "اقرأ ألف صفحة", I.ImportContacts, s.allPages, 1000),
        Medal("جلسة عميقة", "٤٥ دقيقة بلا انقطاع", I.SelfImprovement, s.int("longest") / 60, 45),
        Medal("وِرد مكتمل", "أتمّ وِردك عشر مرات", I.CheckCircle, s.int("goals"), 10),
        Medal("صائد الفوائد", "احفظ عشرة مقتطفات", I.FormatQuote, s.quotes.size, 10),
        Medal("جامع الدرر", "احفظ خمسين مقتطفًا", I.Diamond, s.quotes.size, 50),
        Medal("زائر الأجنحة", "اقرأ من أجنحة المكتبة كلها", I.Explore, halls, 8),
        Medal("رحّالة القرون", "اقرأ لمؤلفين من خمسة قرون", I.Public, ages, 5),
        Medal("ذاكرة راسخة", "راجع عشرين مقتطفًا", I.Cards, s.int("reviews"), 20),
        Medal("صاحب همّة", "أتمّ ثلاثين مهمة يومية", I.Bolt, s.int("quests"), 30)
    )
}

@Composable
fun Journey() {
    val s = lib
    val ctx = LocalContext.current
    val white = Color.White
    val mine = myGlass()
    Page("رحلتي", extra = { Round(I.Share, "شارك رحلتك", white, white.copy(.13f)) { shareHarvest(ctx, mine, s.allMinutes, s.allPages, s.streak, "") } }, gap = 22, head = {
        Row(fill.padding(top = 12.dp, bottom = 4.dp), Arrangement.SpaceBetween) {
            Fact(hours(s.allMinutes), "قرأت", color = white, quiet = white.copy(.78f)); Fact(ar(s.streak), unit(s.streak, "أيام متتابعة", "يومًا متتابعًا", "يوم متتابع"), color = white, quiet = white.copy(.78f))
            Fact(ar(s.allPages), unit(s.allPages, "صفحات", "صفحة"), color = white, quiet = white.copy(.78f)); if (s.finished > 0) Fact(ar(s.finished), unit(s.finished, "ختمات", "ختمة"), color = white, quiet = white.copy(.78f)) else Fact(ar(s.readingDays), unit(s.readingDays, "أيام قراءة", "يوم قراءة"), color = white, quiet = white.copy(.78f))
        }
    }) {
        var tab by rememberSaveable { mutableIntStateOf(0) }
        Tabs(listOf("قراءتي", "الأوسمة", "خزانتي"), tab) { tab = it }
        if (tab == 2) { Cabinet(); SkyCollection() }
        if (tab == 1) Medals()
        if (tab == 0) Readings()
    }
}

@Composable
private fun Readings() {
    val s = lib
    Column(fill, Arrangement.spacedBy(22.dp)) {
        StarWeek(true)
        Column(Modifier.padding(top = 4.dp)) {
            Stat(I.LocalFireDepartment, "أطول تتابع", daysWord(s.longestStreak)); Stat(I.Schedule, "أطول جلسة", minutesWord(s.int("longest") / 60)); Stat(I.EventAvailable, "أيام قرأت فيها", daysWord(s.readingDays))
            if (s.speed > 0) Stat(I.Bolt, "سرعتك", "${ar(s.speed)} كلمة في الدقيقة")
            Txt(if (s.graceUsed) "حُفظ تتابعك بيوم السماح الأسبوعي." else "فاتك يوم؟ لك يوم سماح كل أسبوع، فلا ينقطع التتابع.", 13, P.muted, mod = Modifier.padding(top = 10.dp))
        }
        Year()
        Fields()
    }
}

/** أقرب وسام أولًا، ثم ما ناله القارئ، ثم ما ينتظره. */
@Composable
private fun Medals() {
    val list = medals(lib)
    val (got, rest) = list.partition { it.have >= it.need }
    val waiting = rest.sortedByDescending { it.have.toFloat() / it.need }
    @Composable fun grid(all: List<Medal>) = all.chunked(3).forEach { row ->
        Row(fill.height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) {
            row.forEach { MedalTile(it, Modifier.weight(1f).fillMaxHeight()) }
            repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
    Column(fill, Arrangement.spacedBy(12.dp)) {
        waiting.firstOrNull()?.let { m ->
            Row(fill.clip(RoundedCornerShape(24.dp)).clockHorizon(lib.sky, .84f, .3f, true, allWords, null).padding(18.dp), Arrangement.spacedBy(15.dp), Alignment.CenterVertically) {
                Box(Modifier.size(56.dp).background(Color.White.copy(.12f), CircleShape).border(1.4.dp, goldLeaf, CircleShape), Alignment.Center) { Icon(m.icon, null, Modifier.size(26.dp), P.honey) }
                Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
                    Txt("أقرب وسام إليك", 12, P.honey, true)
                    Head(m.title, 19, Color.White)
                    Txt(m.line, 13, Color.White.copy(.85f))
                    Spacer(Modifier.height(4.dp))
                    Meter(m.have.toFloat() / m.need, P.gold, Color.White.copy(.2f))
                    Txt(if (m.have == 0) "لم يبدأ" else "${ar(m.have)} من ${ar(m.need)}", 12, Color.White.copy(.85f))
                }
            }
        }
        if (got.isNotEmpty()) { Section("نلتها  ·  ${ar(got.size)} من ${ar(list.size)}"); grid(got) }
        if (waiting.size > 1) { Section("تنتظرك"); grid(waiting.drop(1)) }
    }
}

@Composable
private fun Stat(icon: ImageVector, title: String, value: String) {
    Row(fill.heightIn(min = 48.dp), Arrangement.spacedBy(13.dp), Alignment.CenterVertically) { Icon(icon, null, Modifier.size(20.dp), P.link); Txt(title, 15, mod = Modifier.weight(1f)); Head(value, 15, P.link) }
    Hair()
}

/** خزانة الساعات: ما فُتح منها يُختار للصفحة الرئيسية. */
@Composable
private fun Cabinet() {
    val s = lib
    val mine = s.chosenGlass.kind
    var studio by remember { mutableStateOf(false) }
    var first by remember { mutableStateOf<Int?>(null) }
    val f = s.feats
    val next = nearestPrize(f) { s.owns(it) }
    Column(fill, Arrangement.spacedBy(12.dp)) {
        Section("خزانة الساعات", "الساعات والرمل") { first = null; studio = true }
        if (studio) ClockStudio(first) { studio = false }
        Row(Modifier.layoutWide(20.dp).horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp), Arrangement.spacedBy(11.dp)) {
            casesByTime.forEach { g ->
                val i = g.kind
                val gate = prize("g$i")
                val open = s.owns(gate.key)
                Column(
                    Modifier.width(112.dp).press { if (open) { s.set("glass", i); s.notice = "وُضعت «${g.name}» في صفحتك الرئيسية" } else { first = i; studio = true } }.clip(RoundedCornerShape(20.dp)).dial(.5f, 72.dp, 0f, 14.dp, 26)
                        .then(if (i == mine) Modifier.border(2.dp, goldLeaf, RoundedCornerShape(20.dp)) else Modifier).padding(vertical = 13.dp, horizontal = 8.dp).semantics(true) { contentDescription = g.name + if (open) "، مفتوحة" else "، لم تُفتح بعد" },
                    Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally
                ) {
                    Canvas(Modifier.size(74.dp, 119.dp).alpha(if (open) 1f else .45f)) { hourglass(g.copy(sand=s.chosenGlass.sand), .45f, 0f, false, glow = if (open) .9f else 0f) }
                    Txt(g.name, 13, Color.White, true, lines = 1)
                    if (open) Txt(if (i == mine) "في صفحتك" else "اخترها", 12, P.honey) else Row(verticalAlignment = Alignment.CenterVertically) { Icon(I.Lock, null, Modifier.size(12.dp), Color.White.copy(.8f)); Spacer(Modifier.width(4.dp)); Txt(ar((gate.fraction(f) * 100).toInt()) + "٪", 12, Color.White.copy(.85f)) }
                }
            }
        }
        if (next != null) { Txt("أقرب ما يُفتح لك", 14, P.muted, mod = Modifier.padding(top = 4.dp)); Road(next, f) }
        Txt("كلما علت الساعة طال طريقها. وما فتحته يبقى لك.", 13, P.muted)
    }
}

/** أثر ٢٦ أسبوعًا، من الأحدث يمينًا. */
@Composable
private fun Year() {
    val s = lib
    val today = s.day
    var picked by remember { mutableStateOf<java.time.LocalDate?>(null) }
    Column(fill, Arrangement.spacedBy(12.dp)) {
        Section("سنة القراءة")
        val weeks = 26
        val start = today.minusDays(((today.dayOfWeek.value % 7) + (weeks - 1) * 7).toLong())
        LazyRow(horizontalArrangement = Arrangement.spacedBy(4.dp), reverseLayout = false) {
            items(weeks) { back ->
                val w = weeks - 1 - back
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    repeat(7) { d ->
                        val date = start.plusDays((w * 7 + d).toLong())
                        val m = if (date.isAfter(today)) -1 else s.minutesOn(date)
                        Box(Modifier.size(18.dp).background(when { m < 0 -> Color.Transparent; m == 0 -> P.soft; m >= s.goal -> P.gold; else -> P.teal.copy(.30f + .6f * m / s.goal) }, RoundedCornerShape(6.dp)).then(if (m >= 0) Modifier.clickable { picked = date }.semantics { contentDescription = "${ar(date)}، ${minutesWord(m)}" } else Modifier))
                    }
                }
            }
        }
        val p = picked
        if (p != null) Txt("${ar(p.dayOfMonth)} ${monthName(p.toString()).substringBeforeLast(' ')}: ${if (s.minutesOn(p) == 0) "لم تقرأ" else minutesWord(s.minutesOn(p)) + if (s.pagesOn(p) > 0) " و${pagesWord(s.pagesOn(p))}" else ""}", 15, P.ink, true)
        Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(13.dp).background(P.teal.copy(.6f), RoundedCornerShape(4.dp))); Txt("قرأت", 13, P.muted)
            Spacer(Modifier.width(6.dp)); Box(Modifier.size(13.dp).background(P.gold, RoundedCornerShape(4.dp))); Txt("أتممت وِردك", 13, P.muted)
        }
    }
}

/** أين ذهب وقتك: الأجنحة والقرون التي قرأت منها فعلًا. */
@Composable
private fun Fields() {
    val s = lib
    val n = nav
    val rows = halls.mapIndexed { i, h -> i to h.cats.sumOf { s.int("cat-$it") } }.filter { it.second > 0 }.sortedByDescending { it.second }
    if (rows.isEmpty()) return
    Column(fill, Arrangement.spacedBy(14.dp)) {
        Section("أين ذهب وقتك")
        val high = rows.first().second
        rows.forEach { (i, m) ->
            Column(fill.press { n.open("hall", arg = i) }, Arrangement.spacedBy(5.dp)) {
                Row { Txt(halls[i].title, 15, P.ink, mod = Modifier.weight(1f)); Txt(hours(m), 13, P.muted) }
                Meter(m.toFloat() / high, P.link)
            }
        }
    }
    val ages = (1..15).filter { s.int("cen-$it") > 0 }
    if (ages.isNotEmpty()) Tile {
        Head("جالست أهل ${if (ages.size == 1) "قرن واحد" else if (ages.size == 2) "قرنين" else "${ar(ages.size)} قرون"}", 16)
        Row(fill, Arrangement.spacedBy(4.dp)) {
            (1..15).forEach { c -> Box(Modifier.weight(1f).height(34.dp).background(if (c in ages) P.gold else P.soft, RoundedCornerShape(7.dp)), Alignment.Center) { Txt(ar(c), 11, if (c in ages) P.night else P.muted, c in ages, tall = 1.1f) } }
        }
    }
}

@Composable
private fun MedalTile(m: Medal, mod: Modifier) {
    val got = m.have >= m.need
    Column(
        mod.clip(RoundedCornerShape(20.dp)).background(if (got) P.cream else P.card).padding(horizontal = 8.dp, vertical = 14.dp),
        Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally
    ) {
        Box(Modifier.size(44.dp).background(if (got) goldLeaf else SolidColor(P.soft), CircleShape), Alignment.Center) {
            Icon(m.icon, null, Modifier.size(21.dp), if (got) Color(0xff3A2903) else P.muted.copy(.7f))
        }
        Head(m.title, 14, center = true, lines = 1)
        Txt(m.line, 12, P.muted, center = true, lines = 2, tall = 1.45f)
        Spacer(Modifier.weight(1f))
        if (!got) { Meter(m.have.toFloat() / m.need, P.teal, height = 4); Txt(if (m.have == 0) "لم يبدأ" else "${ar(m.have)} من ${ar(m.need)}", 11, P.muted, tall = 1.2f) }
    }
}
