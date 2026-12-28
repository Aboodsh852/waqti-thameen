package app.waqti.thameen

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.time.*

/** المواعيد تُحسب بتوقيت إربد، والحقائق واحدة في النظامين. */
class RakwaTest {
    private val text = File("src/main/assets/rakwa.json").readText()
    private val place = Place(JSONObject(text))
    private fun at(day: Int, time: String, zone: String = "Asia/Amman") = ZonedDateTime.of(LocalDate.of(2026, 12, 27).plusDays(day.toLong()), LocalTime.parse(time), ZoneId.of(zone)) // 0 = Sunday
    private fun door(day: Int, time: String, zone: String = "Asia/Amman") = doorOf(place, at(day, time, zone)).let { it.door to it.text }

    @Test fun bothAppsCarryTheSameFacts() {
        assertEquals(text, File("../../ios/Content/rakwa.json").readText())
        for (c in place.corners) assertTrue(c.photo, File("src/main/assets/rakwa/${c.photo}.webp").length() > 10_000 && File("../../ios/Content/rakwa/${c.photo}.webp").length() > 10_000)
        assertTrue(place.map.startsWith("https://") && place.phone.startsWith("+962"))
    }

    @Test fun hoursAreSaidAsPeopleSayThem() {
        assertEquals(listOf("١:٣٠ ظهرًا", "٥:٣٠ مساءً", "١٢ ليلًا", "٩ صباحًا", "١٢ ظهرًا", "٤ عصرًا", "٩:٠٥ ليلًا"), listOf(810, 1050, 1440, 540, 720, 960, 1265).map { hourSaid(it) })
    }

    @Test fun daysWithTheSameHoursShareALine() {
        assertEquals("السبت إلى الثلاثاء، والخميس", daysSaid(listOf(6, 7, 1, 2, 4)))
        assertEquals("السبت والأحد", daysSaid(listOf(7, 6)))
        assertEquals(listOf("السبت إلى الثلاثاء، والخميس" to "من ١:٣٠ ظهرًا إلى ١٢ ليلًا", "الجمعة" to "من ٥:٣٠ مساءً إلى ١٢ ليلًا", "الأربعاء" to "للنساء، من الصباح حتى المساء"), timetable(place).map { daysSaid(it.first) to it.second })
    }

    @Test fun theDoorFollowsTheClockOfIrbid() {
        assertEquals(Door.OPEN to "مفتوح الآن، حتى ١٢ ليلًا", door(0, "13:30"))
        assertEquals(Door.OPEN to "مفتوح الآن، حتى ١٢ ليلًا", door(0, "23:59"))
        assertEquals(Door.SHUT to "مغلق الآن، يفتح ١:٣٠ ظهرًا", door(0, "13:29"))
        assertEquals(Door.SHUT to "مغلق الآن، يفتح ١:٣٠ ظهرًا", door(1, "00:00"))
        assertEquals(Door.SHUT to "مغلق الآن، يفتح ٥:٣٠ مساءً", door(5, "17:00"))
        assertEquals(Door.OPEN to "مفتوح الآن، حتى ١٢ ليلًا", door(5, "17:30"))
        assertEquals(Door.WOMEN to "اليوم للنساء", door(3, "10:00"))
        // a reader in Tokyo sees what a reader in Irbid sees
        assertEquals(Door.OPEN to "مفتوح الآن، حتى ١٢ ليلًا", door(1, "02:00", "Asia/Tokyo"))
    }

    @Test fun anEarlyCloseSaysWhenItOpensNext() {
        val early = Place(JSONObject(text).put("hours", JSONObject("""{"1":[600,720],"2":[600,720],"4":[600,720]}""")))
        assertEquals("مغلق الآن، يفتح غدًا ١٠ صباحًا", doorOf(early, at(1, "12:00")).text)
        assertEquals("مغلق الآن، وغدًا للنساء", doorOf(early, at(2, "15:00")).text)
        assertEquals("مغلق الآن، يفتح الاثنين ١٠ صباحًا", doorOf(early, at(4, "15:00")).text)
        assertEquals(Door.CLOSED to "مغلق اليوم للصيانة", doorOf(Place(JSONObject(text).put("closed", "مغلق اليوم للصيانة")), at(0, "15:00")).let { it.door to it.text })
    }
}
