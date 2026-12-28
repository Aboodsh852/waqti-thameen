package app.waqti.thameen

import org.junit.Assert.*
import org.junit.Test

class OrbitTest {
    @Test fun materialAndCaseIdsPreserveOldPreferences() {
        assertEquals(listOf(0,1,2,3,4,5),glasses.map { it.kind })
        assertEquals(listOf(5,0,4,1,2,3),casesByTime.map { it.kind })
        assertEquals(casesByTime.map { it.need },casesByTime.map { it.need }.sorted())
        for (g in glasses) prize("g${g.kind}").let { assertEquals(g.name,it.name); assertEquals(g.need,it.amount) }
        for (m in sands) assertEquals(m.name,prize("s${m.id}").name)
        assertEquals(12,prizes.map { it.key }.toSet().size)
    }

    @Test fun everyStepOfTheLadderIsLongerThanTheOneBefore() {
        for (side in listOf('g','s')) {
            val road=prizes.filter { it.key[0] == side }
            assertEquals(0,road.first().amount)
            for (i in 2 until road.size) assertTrue(road[i].key,road[i].amount-road[i-1].amount > road[i-1].amount-road[i-2].amount)
            assertTrue(road.drop(2).all { it.times > 0 && it.deed != Deed.NONE })
        }
    }

    @Test fun timeAloneDoesNotOpenTheFarOnes() {
        val moon=prize("g4")
        assertFalse(moon.met(Feats(minutes=5000,grains=5000)))
        assertFalse(moon.met(Feats(minutes=900,grains=999,streak=30)))
        assertTrue(moon.met(Feats(minutes=900,grains=1000,streak=7)))
        // الرمل بالدقائق وحدها: حبّات المهام لا تقرّبه
        assertFalse(prize("s1").met(Feats(minutes=119,grains=9000)))
        assertTrue(prize("s1").met(Feats(minutes=120,grains=120)))
        assertTrue(prizes.none { it.fraction(Feats(100000,100000)) > 1f })
        assertEquals("٣٤٠ حبّة، وتتابع ٧ أيام",moon.left(Feats(minutes=500,grains=660,streak=2)))
        assertEquals("ختم كتاب كامل",prize("g1").left(Feats(minutes=4000,grains=4000)))
        assertEquals("إتمام وِردك ٢٠ مرة",prize("s2").left(Feats(minutes=900,grains=900)))
    }

    @Test fun whatWasOpenStaysOpen() {
        assertTrue(keptBefore(0,0).isEmpty())
        assertEquals(setOf("g0","g4","s1"),keptBefore(9,9))
        assertEquals(setOf("g0","g4","g1","g2","s1","s2","s3","s4","s5"),keptBefore(1462,1600))
        assertEquals(11-1,keptBefore(5000,5000).size)
    }

    @Test fun oneBookIsProposedByLengthAndGoal() {
        val list=choices("1969\t0\t1\tسطر\nسطر ناقص\n12718\t3\t2\tسطر آخر")
        assertEquals(listOf(1969,12718),list.map { it.id })
        assertEquals(listOf(1,2),list.map { it.level })
        assertEquals(listOf(1,1,2,3),listOf(28,150,300,301).map { lengthClass(it) })
        assertEquals(287,bookMinutes(230))
        assertEquals(15,daysAt(287,20))
        assertEquals(1,daysAt(1,120))
    }

    @Test fun millisecondProgressNeverFinishesEarly() {
        for (minutes in listOf(1,5,25,120,180)) {
            val ms=minutes*60_000L
            assertEquals(0f,sandPosition(0,minutes),0f)
            assertEquals(.5f,sandPosition(ms/2,minutes),0f)
            assertTrue(sandPosition(ms-1,minutes)<1f)
            assertEquals(1f,sandPosition(ms+1,minutes),0f)
            assertTrue(sandPosition(12358,minutes)>sandPosition(12357,minutes))
        }
        assertEquals(0f,sandPosition(3600000,0),0f)
        assertEquals(.5f,sandPosition(5400000,0),0f)
        assertEquals(.5f,sandPosition(0,5,150000),0f)
        assertEquals(0f,sandPosition(0,0,300000),0f)
    }

    @Test fun leaningDoesNotLeaveAStreamInMidAirOrGoThroughTheFloor() {
        assertEquals(.445f,impactDepth(-.5f,0f),.0001f)
        for (i in 0..19) {
            val theta=i/100f
            assertEquals(impactDepth(-.5f,theta),impactDepth(-.5f,-theta),.0001f)
            assertTrue(impactDepth(-.985f,theta)<=.93f)
            assertTrue(impactDepth(-.5f,theta)>=.445f)
        }
    }
    @Test fun quartersUseSecondsAndNeverGrantUnsavedRewards() {
        val a=DailyOrbit(20,4,59)
        assertEquals(0,a.stars)
        assertEquals(1,a.copy(seconds=60).stars)
        assertEquals(2,a.copy(seconds=360).stars)
        assertEquals(3,a.copy(seconds=660).stars)
        assertEquals(4,a.copy(seconds=960).stars)
        assertFalse(a.copy(seconds=959).dailyHit)
        assertTrue(a.copy(seconds=960).dailyHit)
        assertEquals(0,chosenSky(a.credited,1))
        assertEquals(1f,a.copy(seconds=1960).fraction,0f)
    }
    @Test fun shortcutCanFillEvenOneMinute() {
        assertEquals(1,DailyOrbit(20,19,0).session)
        assertEquals(17,DailyOrbit(20,3,0).session)
        assertEquals(5,DailyOrbit(20,20,0).session)
        assertEquals(5,DailyOrbit(20,39,0).session)
        assertEquals(180,DailyOrbit(180,0,0).session)
        assertFalse(DailyOrbit(20,20,999).dailyHit)
    }
    @Test fun unlocksRequireReadingAndAnExplicitChoice() {
        assertEquals(0,chosenSky(4,1))
        assertEquals(1,chosenSky(5,1))
        assertEquals(0,chosenSky(29,2))
        assertEquals(2,chosenSky(30,2))
        assertEquals(0,chosenSky(89,3))
        assertEquals(3,chosenSky(90,3))
        assertEquals(0,chosenSky(600,7))
        assertEquals(0,chosenSky(600,-1))
        assertEquals(3,newSky(125,123))
        assertNull(newSky(125,10))
        assertNull(newSky(90,0))
        assertNull(newSky(89,1))
    }
    @Test fun theNearestRewardIsASkyFirstThenWhatIsMostOfTheWay() {
        assertEquals("فجر الوادي",nextReward(Feats(0,0))?.name)
        assertTrue(nextReward(Feats(60,60))!!.isSky)
        val far=nextReward(Feats(110,140))!!
        assertFalse(far.isSky)
        assertEquals("ساعة الفيروز",far.name)
        assertTrue(far.label.contains("١٠ حبّات"))
        assertNull(nextReward(Feats(20000,30000,400,20,300,8,90)))
    }
    @Test fun safeWithOldOrMalformedValues() {
        val bad=DailyOrbit(-1,-3,-1)
        assertEquals(0,bad.stars)
        assertEquals(5,bad.duration)
        assertEquals(180,DailyOrbit(Int.MAX_VALUE,0,0).session)
        assertEquals(4,DailyOrbit(5,Int.MAX_VALUE,Int.MAX_VALUE).stars)
        assertEquals(0,availableSky(-1))
    }
}
