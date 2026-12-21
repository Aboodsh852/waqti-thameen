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

data class ReadingReward(val name: String, val left: Int, val span: Int, val isSky: Boolean) {
    val fraction get() = (1f - left.toFloat() / span.coerceAtLeast(1)).coerceIn(0f,1f)
    val label get() = if (isSky) "بقي " + minutesWord(left) + " لفتح «" + name + "»"
        else "بقي " + grainsWord(left) + " لفتح «" + name + "»"
}
fun nextReward(total: Int, grains: Int): ReadingReward? {
    val i = availableSky(total)
    val j = unlocked(grains)
    val sky = skyRewards.getOrNull(i + 1)
    val glass = glasses.getOrNull(j + 1)
    val left = sky?.let { it.minutes - total.coerceAtLeast(0) }
    val need = glass?.let { it.need - grains.coerceAtLeast(0) }
    return when {
        sky != null && left != null && (need == null || left <= need) ->
            ReadingReward(sky.name, left, sky.minutes - skyRewards[i].minutes, true)
        glass != null && need != null -> ReadingReward(glass.name, need, glass.need - glasses[j].need, false)
        else -> null
    }
}
