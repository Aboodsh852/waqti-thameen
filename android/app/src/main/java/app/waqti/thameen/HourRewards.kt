package app.waqti.thameen

/** These rewards come from reading minutes alone. The existing glass collection also earns quest grains. */
data class SkyReward(val name: String, val minutes: Int)
val skyRewards = listOf(
    SkyReward("ليل الفيروز", 0),
    SkyReward("فجر الوادي", 5),
    SkyReward("شفق الرّمّان", 30),
    SkyReward("أضواء الشمال", 90)
)
fun availableSky(minutes: Int) = skyRewards.indexOfLast { it.minutes <= minutes }.coerceAtLeast(0)
fun chosenSky(minutes: Int, choice: Int) = if (choice in 0..availableSky(minutes)) choice else 0
val Library.sky get() = chosenSky(allMinutes, int("readingSky"))
fun newSky(total: Int, earned: Int): Int? =
    availableSky(total).takeIf { earned > 0 && it > availableSky((total - earned.coerceAtLeast(0)).coerceAtLeast(0)) }

/** Day progress is a preview until the session is explicitly saved. A break adds no time. */
data class DailyOrbit(val target: Int, val saved: Int, val seconds: Int) {
    val duration get() = target.coerceIn(5,180)
    val credited get() = saved.coerceIn(0,1440)
    val live get() = seconds.coerceIn(0,21600)
    val remaining get() = (duration - credited).coerceAtLeast(0)
    val session get() = if (remaining > 0) remaining else 5
    val current get() = credited + live / 60
    val fraction get() = ((credited * 60 + live) / (60f * duration)).coerceIn(0f,1f)
    val stars get() = ((credited * 60 + live) * 4 / (60 * duration)).coerceIn(0,4)
    val dailyHit get() = remaining > 0 && live >= remaining * 60
    val shortLabel get() = if (remaining > 0) "أكمل في " + ar(remaining) + " د" else "زد ٥ دقائق"
    val next get() = (duration - current).coerceAtLeast(0)
    val dayLabel get() = when {
        dailyHit -> "بلغت وِردك، احفظ الجلسة"
        remaining == 0 -> "اكتمل وِرد اليوم"
        current == 0 -> "وِردك " + minutesWord(duration)
        else -> "بقي لوِردك " + minutesWord(next)
    }
}

/** عمل يُطلب مع وقت القراءة: الساعات والرمال البعيدة لا تُفتح بطول الجلوس وحده. */
enum class Deed(val said: (Int) -> String) {
    NONE({ "" }),
    STREAK({ "تتابع " + daysWord(it).bent() }),
    BOOKS({ if (it == 1) "ختم كتاب كامل" else "ختم " + booksWord(it).bent() }),
    GOALS({ "إتمام وِردك " + ar(it) + " " + unit(it, "مرات", "مرة") }),
    HALLS({ "القراءة من " + ar(it) + " مجالات" }),
    QUOTES({ "حفظ " + ar(it) + " " + unit(it, "مقتطفات", "مقتطفًا", "مقتطف") })
}

/** ما بلغه القارئ. الحبّات للساعات، والدقائق للرمال. */
data class Feats(val minutes: Int, val grains: Int, val streak: Int = 0, val books: Int = 0, val goals: Int = 0, val halls: Int = 0, val quotes: Int = 0) {
    fun of(d: Deed) = when (d) { Deed.NONE -> 0; Deed.STREAK -> streak; Deed.BOOKS -> books; Deed.GOALS -> goals; Deed.HALLS -> halls; Deed.QUOTES -> quotes }
}

/** ساعة أو رمل، وما يُفتح به: قدر من القراءة، وعمل معه. */
data class Prize(val key: String, val name: String, val amount: Int, val deed: Deed = Deed.NONE, val times: Int = 0) {
    val sand get() = key[0] == 's'
    val id get() = key.drop(1).toInt()
    fun have(f: Feats) = if (sand) f.minutes else f.grains
    fun done(f: Feats) = f.of(deed)
    fun met(f: Feats) = have(f) >= amount && done(f) >= times
    fun fraction(f: Feats): Float {
        val time = if (amount <= 0) 1f else (have(f).toFloat() / amount).coerceIn(0f, 1f)
        return if (times == 0) time else time * .7f + (done(f).toFloat() / times).coerceIn(0f, 1f) * .3f
    }
    /** ما بقي منه، بكلام قصير. */
    fun left(f: Feats): String {
        val time = (amount - have(f)).takeIf { it > 0 }?.let { if (sand) if (it < 60) minutesWord(it) else hours(it) else grainsWord(it) }
        return listOfNotNull(time, deed.said(times).takeIf { done(f) < times }).joinToString("، و")
    }
}

/** سلّم يطول كلما علا: أوله في أيام، وآخره في سنين. الأرقام نفسها في الآيفون. */
val prizes = listOf(
    Prize("g5", "سكينة", 0),
    Prize("g0", "ساعة الفيروز", 150),
    Prize("g4", "مدار القمر", 1000, Deed.STREAK, 7),
    Prize("g1", "ساعة العاج", 3500, Deed.BOOKS, 1),
    Prize("g2", "ساعة الفضة", 10000, Deed.STREAK, 40),
    Prize("g3", "ساعة الذهب", 25000, Deed.BOOKS, 10),
    Prize("s0", "رمل الكهرمان", 0),
    Prize("s1", "الرمل المضيء", 120),
    Prize("s2", "رمل الورد", 900, Deed.GOALS, 20),
    Prize("s3", "غبار النجوم", 3000, Deed.HALLS, 4),
    Prize("s4", "جمر الغروب", 8000, Deed.QUOTES, 40),
    Prize("s5", "ثلج القمر", 18000, Deed.GOALS, 200)
)
fun prize(key: String) = prizes.first { it.key == key }

/** ما كان مفتوحًا بالسلّم القديم يبقى لصاحبه. */
fun keptBefore(minutes: Int, grains: Int): Set<String> = if (minutes <= 0) emptySet() else buildSet {
    listOf("g0" to 0, "g4" to 0, "g1" to 300, "g2" to 1500, "g3" to 5000).forEach { (k, n) -> if (grains >= n) add(k) }
    listOf("s1" to 0, "s2" to 10, "s3" to 25, "s4" to 45, "s5" to 120).forEach { (k, n) -> if (minutes >= n) add(k) }
}

val Library.feats get() = Feats(allMinutes, grains, longestStreak, finished, int("goals"),
    halls.count { h -> h.cats.any { int("cat-$it") > 0 } }, quotes.size)
/** ما كان لصاحب هذه المكتبة قبل السلّم الجديد، ومعه ما اختاره بيده. */
fun Library.kept(): Set<String> = if (flag("ladder")) emptySet() else keptBefore(allMinutes, grains) +
    listOfNotNull(int("glass", 5).takeIf { it in 0..4 }?.let { "g$it" }, int("readingSand").takeIf { it in 1..5 }?.let { "s$it" })
/** ما فُتح مرة لا يُغلق، ولو حُذف مقتطف أو كتاب بعده. */
fun Library.owns(key: String) = flag("own-$key") || prize(key).let { it.amount == 0 || it.met(feats) } || key in kept()

/** أقرب ما لم يُفتح: الدرجة التالية من الساعات أو التالية من الرمال، أيهما أدنى. */
fun nearestPrize(f: Feats, owned: (String) -> Boolean) = listOfNotNull(prizes.firstOrNull { !it.sand && !owned(it.key) }, prizes.firstOrNull { it.sand && !owned(it.key) })
    .maxByOrNull { it.fraction(f) }
data class ReadingReward(val name: String, val label: String, val fraction: Float, val isSky: Boolean)
/** أقرب ما ينتظر القارئ: منظر أو ساعة أو رمل. */
fun nextReward(f: Feats, owned: (String) -> Boolean = { prize(it).met(f) }): ReadingReward? {
    val at = availableSky(f.minutes)
    val sky = skyRewards.getOrNull(at + 1)?.let { ReadingReward(it.name, "بقي " + minutesWord(it.minutes - f.minutes) + " لفتح «" + it.name + "»",
        (f.minutes - skyRewards[at].minutes).toFloat() / (it.minutes - skyRewards[at].minutes), true) }
    val near = nearestPrize(f, owned)
        ?.let { ReadingReward(it.name, "لفتح «" + it.name + "»: " + it.left(f), it.fraction(f), false) }
    return sky ?: near
}
fun Library.nextReward() = nextReward(feats) { owns(it) }

data class SandKind(val id: Int, val name: String, val color: Long, val light: Long,
    val red: Float, val green: Float, val blue: Float, val glow: Float)

val sands = listOf(
    SandKind(0, "رمل الكهرمان", 0xffDF9B44, 0xffFFEDAE, 0f, 0f, 0f, 0f),
    SandKind(1, "الرمل المضيء", 0xff16C9BF, 0xff9FFFEA, -1.08f, .31f, .81f, .78f),
    SandKind(2, "رمل الورد", 0xffDF557D, 0xffFFCDD9, .11f, -.46f, .49f, .25f),
    SandKind(3, "غبار النجوم", 0xff8B68EC, 0xffE0D5FF, -.51f, -.43f, 1.05f, .72f),
    SandKind(4, "جمر الغروب", 0xffEF5923, 0xffFFD385, .37f, -.57f, -.34f, .62f),
    SandKind(5, "ثلج القمر", 0xff84C5EF, 0xffEAFAFF, -.63f, .18f, 1.12f, .62f)
)
val Library.chosenGlass get() = glasses[int("glass", 5).takeIf { it in glasses.indices && owns("g$it") } ?: 5]
    .copy(sand = int("readingSand").takeIf { it in sands.indices && owns("s$it") } ?: 0)

// A tilted stream intersects the slope of a 31.5° pile below the summit.
fun impactDepth(peak: Float, lean: Float): Float {
    val gap = (-.055f - peak).coerceIn(0f,.93f)
    val slope = .613f * kotlin.math.abs(kotlin.math.tan(lean.coerceIn(-.19f,.19f)))
    return (gap / (1f-slope)).coerceAtMost(.93f)
}

/** Timed, open and rest sessions use elapsed monotonic time. */
fun sandPosition(elapsedMillis: Long, targetMinutes: Int, breakMillis: Long = 0L): Float {
    if (breakMillis > 0) return (1.0 - breakMillis.coerceAtMost(300000L) / 300000.0).toFloat()
    val elapsed = elapsedMillis.coerceAtLeast(0L)
    return if (targetMinutes <= 0) (elapsed % 3600000L / 3600000.0).toFloat()
        else (elapsed / (targetMinutes.coerceAtMost(180) * 60000.0)).coerceIn(0.0, 1.0).toFloat()
}
