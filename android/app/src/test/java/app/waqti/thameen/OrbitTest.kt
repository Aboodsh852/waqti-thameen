package app.waqti.thameen

import org.junit.Assert.*
import org.junit.Test

class OrbitTest {
    @Test fun materialAndCaseIdsPreserveOldPreferences() {
        assertEquals(listOf(0,1,2,3,4,5),glasses.map { it.kind })
        assertEquals(listOf(0,300,1500,5000),glasses.take(4).map { it.need })
        assertEquals(listOf(5,0,4),casesByTime.filter { it.need == 0 }.map { it.kind })
        for (clock in glasses) {
            assertEquals(clock,selectedCase(clock.kind,clock.need))
            if (clock.need > 0) assertEquals(0,selectedCase(clock.kind,clock.need-1).kind)
        }
        for (sand in sands) {
            assertEquals(sand,selectedSand(sand.id,sand.minutes))
            if (sand.minutes > 0) assertEquals(0,selectedSand(sand.id,sand.minutes-1).id)
        }
        assertEquals(0,selectedSand(-1,9999).id)
        assertEquals(0,selectedCase(32,9999).kind)
    }

    @Test fun everyRewardCrossedInALongSessionCanBeClaimed() {
        assertEquals(listOf(2,3,4,5),newSands(123,114).map {it.id})
        assertEquals(listOf(1,2),newCases(1520,1400).map {it.kind})
        assertTrue(newSands(25,0).isEmpty())
        assertTrue(newCases(5000,0).isEmpty())
        assertEquals(1,nextReward(24,24)?.left)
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
    @Test fun nextMilestoneCanBeGlassOrSky() {
        assertEquals(5,nextReward(0,0)?.left)
        assertTrue(nextReward(0,0)!!.isSky)
        assertFalse(nextReward(42,299)!!.isSky)
        assertEquals(1,nextReward(42,299)?.left)
        assertEquals(1,nextReward(29,29)?.left)
        assertEquals(30,nextReward(90,90)?.left)
        assertTrue(nextReward(90,5000)!!.isSand)
        assertEquals(180,nextReward(120,120)?.left)
        assertNull(nextReward(120,5000))
        assertEquals(1f-1f/25f,nextReward(29,29)!!.fraction,.001f)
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
