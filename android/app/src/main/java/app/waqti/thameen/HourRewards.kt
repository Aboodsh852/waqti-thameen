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

data class ReadingReward(val name: String, val left: Int, val span: Int, val isSky: Boolean, val isSand: Boolean = false) {
    val fraction get() = (1f - left.toFloat() / span.coerceAtLeast(1)).coerceIn(0f,1f)
    val label get() = if (isSky || isSand) "بقي " + minutesWord(left) + " لفتح «" + name + "»"
        else "بقي " + grainsWord(left) + " لفتح «" + name + "»"
}
fun nextReward(total: Int, grains: Int): ReadingReward? {
    val sky = skyRewards.getOrNull(availableSky(total) + 1)
    val case = casesByTime.firstOrNull { it.need > grains.coerceAtLeast(0) }
    val sand = sands.firstOrNull { it.minutes > total.coerceAtLeast(0) }
    return listOfNotNull(
        sky?.let { ReadingReward(it.name, it.minutes - total, it.minutes - skyRewards[availableSky(total)].minutes, true) },
        sand?.let { ReadingReward(it.name, it.minutes - total, it.minutes - sands[it.id - 1].minutes, false, true) },
        case?.let { g -> ReadingReward(g.name, g.need - grains, g.need - casesByTime.last { it.need < g.need }.need, false) }
    ).minByOrNull { it.left }
}

data class SandKind(val id: Int, val name: String, val minutes: Int, val color: Long, val light: Long,
    val red: Float, val green: Float, val blue: Float, val glow: Float)

val sands = listOf(
    SandKind(0, "رمل الكهرمان", 0, 0xffDF9B44, 0xffFFEDAE, 0f, 0f, 0f, 0f),
    SandKind(1, "الرمل المضيء", 0, 0xff16C9BF, 0xff9FFFEA, -1.08f, .31f, .81f, .78f),
    SandKind(2, "رمل الورد", 10, 0xffDF557D, 0xffFFCDD9, .11f, -.46f, .49f, .25f),
    SandKind(3, "غبار النجوم", 25, 0xff8B68EC, 0xffE0D5FF, -.51f, -.43f, 1.05f, .72f),
    SandKind(4, "جمر الغروب", 45, 0xffEF5923, 0xffFFD385, .37f, -.57f, -.34f, .62f),
    SandKind(5, "ثلج القمر", 120, 0xff84C5EF, 0xffEAFAFF, -.63f, .18f, 1.12f, .62f)
)
fun selectedSand(id: Int, total: Int) = sands.getOrNull(id)?.takeIf { it.minutes <= total } ?: sands.first()
val Library.chosenGlass get() = selectedCase(int("glass", 5), grains)
    .copy(sand = selectedSand(int("readingSand"), allMinutes).id)
fun newSands(total: Int, earned: Int) = sands.filter { it.minutes > 0 && total - earned < it.minutes && it.minutes <= total }
fun newCases(grains: Int, earned: Int) = casesByTime.filter { it.need > 0 && grains - earned < it.need && it.need <= grains }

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
