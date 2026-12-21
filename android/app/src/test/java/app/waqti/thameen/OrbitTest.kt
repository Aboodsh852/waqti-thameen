package app.waqti.thameen

import org.junit.Assert.*
import org.junit.Test

class OrbitTest {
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
        assertEquals(210,nextReward(90,90)?.left)
        assertNull(nextReward(90,5000))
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
