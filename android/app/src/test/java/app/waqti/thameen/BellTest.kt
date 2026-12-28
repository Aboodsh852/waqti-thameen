package app.waqti.thameen

import org.junit.Assert.*
import org.junit.Test
import java.time.*

/** متى يرنّ التذكير، وماذا يقول. لا يضيع موعد ولا يتكرر، ولا تُقال كلمة لم تعد صحيحة. */
class BellTest {
    private fun at(time: String, zone: String = "Asia/Amman") = LocalDateTime.parse(time).atZone(ZoneId.of(zone))

    @Test fun theNextBellIsTodayOrTomorrow() {
        assertEquals(at("2026-12-28T20:00"), nextBell(at("2026-12-28T19:59:59"), 1200))
        assertEquals(at("2026-12-29T20:00"), nextBell(at("2026-12-28T20:00"), 1200))
        assertEquals(at("2026-12-29T20:00"), nextBell(at("2026-12-28T20:00:00.400"), 1200))
        assertEquals(at("2027-01-01T00:00"), nextBell(at("2026-12-31T23:59"), 0))
        assertEquals(at("2026-12-29T23:59"), nextBell(at("2026-12-29T00:00"), 1439))
    }

    /** المنبّه قد يسبق موعده بلحظة، فيُضبط التالي من بعد دقيقة. */
    @Test fun aBellThatCameAMomentEarlyIsNotSetAgainForTheSameMinute() {
        assertEquals(at("2026-12-29T20:00"), nextBell(at("2026-12-28T19:59:59.300").plusMinutes(1), 1200))
        assertEquals(at("2026-12-30T00:00"), nextBell(at("2026-12-28T23:59:59.300").plusMinutes(1), 0))
        assertEquals(at("2026-12-29T23:59"), nextBell(at("2026-12-28T23:59:00.200").plusMinutes(1), 1439))
    }

    @Test fun summerTimeNeitherLosesABellNorRepeatsIt() {
        val beirut = "Asia/Beirut"
        // in the spring midnight becomes one o'clock: 00:30 comes an hour later that day, and in its own time the day after
        val spring = nextBell(at("2021-03-27T23:50", beirut), 30)
        assertEquals(at("2021-03-28T01:30", beirut), spring)
        assertEquals(at("2021-03-29T00:30", beirut), nextBell(spring.plusMinutes(1), 30))
        // in the autumn the hour before midnight comes twice, and the bell once
        val autumn = nextBell(at("2021-10-30T20:00", beirut), 1410)
        assertEquals(ZoneOffset.ofHours(3), autumn.offset)
        for (later in listOf(1L, 30L, 61L)) assertEquals(at("2021-10-31T23:30", beirut), nextBell(autumn.plusMinutes(later), 1410))
    }

    @Test fun theBellFollowsThePlace() {
        val here = at("2026-12-28T19:00")
        val there = here.withZoneSameInstant(ZoneId.of("Europe/Berlin"))
        assertEquals(Duration.ofHours(1), Duration.between(here, nextBell(here, 1200)))
        assertEquals(Duration.ofHours(3), Duration.between(there, nextBell(there, 1200)))
    }

    private val day = LocalDate.of(2026, 12, 28)
    private fun chains(vararg ago: Long) = ago.map { day.minusDays(it) }.toSet().let { days -> (0L..3L).map { chain(days, day.plusDays(it)).first } }

    @Test fun theStreakGoesOnBreaksOrIsForgivenOnce() {
        assertEquals(listOf(5, 5, 5, 0), chains(0, 1, 2, 3, 4))
        // the day of grace was already spent on the 26th: two days without reading leave only what came after it
        assertEquals(listOf(5, 5, 2, 0), chains(0, 1, 3, 4, 5))
        assertEquals(listOf(4, 4, 0, 0), chains(1, 2, 3, 4))
        assertEquals(listOf(0, 0, 0, 0), chains(9))
        assertTrue(chain(setOf(day.minusDays(2)), day).second)
    }

    private fun say(after: Long, min: Int = 0, book: String = "صيد الخاطر") = reminder(day.plusDays(after), day.toString(), min, 20, "5,5,2", book)

    @Test fun theReminderSaysOnlyWhatIsTrueThatDay() {
        val whole = "بقي ٢٠ دقيقة مع «صيد الخاطر»"
        assertEquals("تتابعك ٥ أيام، أكمله اليوم" to whole, say(0))
        // yesterday's minutes are not today's, and the streak is the one the journey would show
        assertEquals("تتابعك ٥ أيام، أكمله اليوم" to whole, say(1, 20))
        assertEquals("تتابعك يومان، أكمله اليوم" to whole, say(2, 20))
        assertEquals("حان وِردك" to whole, say(3, 20))
        assertEquals("حان وِردك" to whole, say(40, 20))
        // the clock was set back, or the reader flew west
        assertEquals("حان وِردك" to whole, say(-1, 12))
    }

    @Test fun partOfTheDayIsCountedAndAWholeOneIsLeftAlone() {
        assertEquals("أكمل وِردك اليوم" to "بقي ٨ دقائق مع «صيد الخاطر»", say(0, 12))
        assertEquals("أكمل وِردك اليوم" to "بقي من وِردك دقيقتان", say(0, 18, ""))
        assertNull(say(0, 20))
        assertNull(say(0, 35))
    }

    @Test fun nothingKeptYetIsStillAReminder() {
        assertEquals("حان وِردك" to "٢٠ دقيقة تكفي لتبدأ كتابًا", reminder(day, "", 0, 20, "", ""))
        assertEquals("حان وِردك", reminder(day, day.toString(), 0, 20, "1,1,1", "")!!.first)
    }

    @Test fun eachEndHasItsOwnWords() {
        assertEquals("أتممت جلستك", ending(true, 0, 1).first)
        assertEquals("أتممت الجولة ١ من ٣", ending(true, 0, 3).first)
        assertEquals("أتممت جلستك", ending(true, 2, 3).first)
        assertEquals("حان وقت العودة للكتاب", ending(false, 1, 3).first)
    }
}
