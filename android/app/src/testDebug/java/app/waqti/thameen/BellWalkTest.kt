package app.waqti.thameen

import android.Manifest
import android.app.AlarmManager
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.*
import org.robolectric.shadows.ShadowAlarmManager
import org.robolectric.shadows.ShadowBuild
import org.robolectric.shadows.ShadowSystemClock
import java.time.Duration
import java.time.LocalDate
import java.time.ZonedDateTime

/** Every notification from its alarm to its words: lost alarms, a phone started again, a refused permission, and an end that is told once. No live calls. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "ar-rJO-ldrtl-w411dp-h891dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class BellWalkTest {
    init { rehearsal = { obj("none" to true) } }
    @get:Rule val c = createEmptyComposeRule()
    private var scene: ActivityScenario<MainActivity>? = null
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val shade get() = app.getSystemService(NotificationManager::class.java)
    private val notes get() = shadowOf(shade)
    @Before fun begin() { Bell.facing = false; Bell.reading = -10_000L; boot(3); Focus(app).reset() }
    @After fun done() { scene?.close(); rehearsal = null }

    private fun boot(n: Int) = Settings.Global.putInt(app.contentResolver, Settings.Global.BOOT_COUNT, n)
    private fun fire(action: String) = BellReceiver().onReceive(app, Intent(action))
    private fun pass(seconds: Long) = ShadowSystemClock.advanceBy(Duration.ofSeconds(seconds))
    /** Without leave for exact alarms an hour has two: the one that rings in the deepest sleep, and its brother [idle] = false that is late by ten minutes at most. */
    private fun alarms(action: String, idle: Boolean = true) = shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms.filter { shadowOf(it.operation).savedIntent.action == action && it.isAllowWhileIdle == idle }
    /** كما يفعل إطفاء الهاتف والإيقاف القسري. */
    private fun lose() { val m = app.getSystemService(AlarmManager::class.java); for (a in shadowOf(m).scheduledAlarms) a.operation?.let { m.cancel(it) }; shade.cancelAll() }
    private fun words(id: Int) = notes.getNotification(id)?.extras?.let { it.getCharSequence(Notification.EXTRA_TITLE)?.toString() to it.getCharSequence(Notification.EXTRA_TEXT)?.toString() }
    private fun door(id: Int) = shadowOf(notes.getNotification(id).contentIntent).savedIntent.getStringExtra("open")
    private fun keep(day: LocalDate, min: Int) { app.getSharedPreferences("widget", 0).edit().putString("day", day.toString()).putInt("min", min).putInt("goal", 20).putString("run", "5,5,2").putString("book", "صيد الخاطر").commit() }

    @Test fun theDailyBellComesBackWhateverDropsIt() {
        val before = ZonedDateTime.now()
        Bell.remind(app, 1200)
        val due = listOf(before, ZonedDateTime.now()).map { nextBell(it, 1200).toInstant().toEpochMilli() }
        for (why in listOf("", Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED)) {
            if (why != "") { lose(); Assert.assertTrue(alarms("daily").isEmpty()); fire(why) }
            val a = alarms("daily").single()
            Assert.assertTrue(why, a.triggerAtMs in due && a.isAllowWhileIdle)
            Assert.assertEquals(why, AlarmManager.RTC_WAKEUP, a.getType())
            Assert.assertTrue("no permission, no exact alarm", a.windowLengthMs != ShadowAlarmManager.WINDOW_EXACT)
            val brother = alarms("daily", false).single()
            Assert.assertEquals(why, Triple(a.triggerAtMs, AlarmManager.RTC_WAKEUP, 600_000L), Triple(brother.triggerAtMs, brother.getType(), brother.windowLengthMs))
        }
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        fire(AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED)
        Assert.assertEquals(ShadowAlarmManager.WINDOW_EXACT, alarms("daily").single().windowLengthMs)
        Assert.assertTrue("an exact alarm needs no brother", alarms("daily", false).isEmpty())
        ShadowAlarmManager.setCanScheduleExactAlarms(false)
        Bell.wake(app); Assert.assertEquals(2, alarms("daily").size + alarms("daily", false).size)
        Bell.remind(app, -1)
        Assert.assertTrue(alarms("daily").isEmpty() && alarms("daily", false).isEmpty())
    }

    @Test fun twoBellsForOneHourSpeakOnce() {
        val now = ZonedDateTime.now()
        val bell = app.getSharedPreferences("bell", 0)
        Bell.remind(app, now.hour * 60 + now.minute); keep(LocalDate.now().minusDays(1), 20)
        fire("daily")
        Assert.assertNull("its hour is tomorrow", words(1))
        bell.edit().putLong("due", System.currentTimeMillis()).commit(); fire("daily")
        Assert.assertNotNull(words(1))
        Assert.assertTrue("tomorrow is set", bell.getLong("due", 0) > System.currentTimeMillis() + 80_000_000L)
        shade.cancelAll(); fire("daily")
        Assert.assertNull("the brother came first", words(1))
    }

    @Test fun theReminderFollowsWhatWasRead() {
        val today = LocalDate.now()
        keep(today.minusDays(1), 20); fire("daily")
        Assert.assertEquals("تتابعك ٥ أيام، أكمله اليوم" to "بقي ٢٠ دقيقة مع «صيد الخاطر»", words(1))
        Assert.assertTrue("gone with its day", notes.getNotification(1).timeoutAfter in 1L..90_000_000L)
        keep(today.minusDays(6), 20); fire("daily")
        Assert.assertEquals("حان وِردك" to "بقي ٢٠ دقيقة مع «صيد الخاطر»", words(1))
        // قرأ بعد أن وصله التذكير: يُصحَّح بلا صوت، ثم يُرفع
        keep(today, 12); Bell.renew(app)
        Assert.assertEquals("أكمل وِردك اليوم" to "بقي ٨ دقائق مع «صيد الخاطر»", words(1))
        Assert.assertTrue((notes.getNotification(1).flags and Notification.FLAG_ONLY_ALERT_ONCE) != 0)
        keep(today, 20); Bell.renew(app)
        Assert.assertNull(notes.getNotification(1))
        fire("daily")
        Assert.assertNull(notes.getNotification(1))
        // ومن أزاحه لا يعود إليه
        keep(today, 12); Bell.renew(app)
        Assert.assertNull(notes.getNotification(1))
    }

    @Test fun whatIsKeptIsWhatTheReaderSees() {
        val s = Library(app)
        for (d in listOf(0L, 1L, 3L, 4L, 5L)) s.set("min-" + s.day.minusDays(d), 8)
        s.flush()
        val w = app.getSharedPreferences("widget", 0)
        Assert.assertEquals(listOf(5, 5, 2), s.streaks)
        Assert.assertEquals("5,5,2", w.getString("run", ""))
        Assert.assertEquals(s.streak, s.streaks.first())
        Assert.assertEquals(s.day.toString() to 8, w.getString("day", "") to w.getInt("min", 0))
    }

    @Test fun anotherAccountLeavesNothingBehind() {
        rehearsal = { path -> if (path == "shelf") obj("version" to 1, "data" to JSONObject()) else obj("none" to true) }
        val s = Library(app); s.ready = true
        val f = Library::class.java.getDeclaredField("account\$delegate").apply { isAccessible = true }
        @Suppress("UNCHECKED_CAST") (f.get(s) as androidx.compose.runtime.MutableState<JSONObject?>).value = obj("id" to "reader1", "name" to "أحمد", "token" to "test")
        keep(LocalDate.now().minusDays(1), 20); fire("daily")
        val clock = Focus(app, "reader1"); clock.aim(25); clock.start()
        Assert.assertEquals("بقي ٢٠ دقيقة مع «صيد الخاطر»", words(1)?.second); Assert.assertNotNull(words(2))
        runBlocking { s.leave() }
        Assert.assertEquals("guest", s.owner)
        Assert.assertNull(words(2)); Assert.assertTrue(alarms("end").isEmpty())
        Assert.assertEquals("حان وِردك" to "٢٠ دقيقة تكفي لتبدأ كتابًا", words(1))
        fire(Intent.ACTION_BOOT_COMPLETED)
        Assert.assertNull("the clock of the one who left stays still", words(2))
    }

    @Test fun whoeverIsReadingIsNotReminded() {
        keep(LocalDate.now().minusDays(1), 20)
        Bell.reading = SystemClock.elapsedRealtime(); fire("daily")
        Assert.assertNull("in a book", notes.getNotification(1))
        pass(10)
        val f = Focus(app, "reader1"); f.aim(25); f.start(); fire("daily")
        Assert.assertNull("by the clock", notes.getNotification(1))
        pass(2160); fire("daily")
        Assert.assertNotNull("a forgotten clock is not reading", words(1))
        f.erase()
    }

    /** أُطفئ الهاتف في وسط الجلسة ولم يفتح القارئ التطبيق بعدها: كان التذكير يسكت كل يوم حتى يفتحه. */
    @Test fun aSessionCutByARestartDoesNotSilenceTheDaysAfterIt() {
        keep(LocalDate.now().minusDays(1), 20)
        fun restart(n: Int, minutes: Long) {
            lose(); boot(n)
            app.getSharedPreferences("focus-reader1", 0).edit().putLong("from", System.currentTimeMillis() - minutes * 60_000L).commit()
            fire(Intent.ACTION_BOOT_COMPLETED); fire("daily")
        }
        for (target in listOf(25, 0)) {
            val f = Focus(app, "reader1"); f.reset(); f.aim(target); f.start()
            restart(20 + target, 10)
            Assert.assertNull("$target: he may still be reading", words(1))
            restart(21 + target, 24 * 60)
            Assert.assertEquals("$target: the day after", "تتابعك ٥ أيام، أكمله اليوم", words(1)?.first)
            shade.cancelAll(); f.reset()
        }
    }

    @Test fun theEndIsToldOnceAndOnlyWhenItCame() {
        val f = Focus(app, "reader1"); f.aim(25); f.start()
        val end = SystemClock.elapsedRealtime() + 1_500_000L
        val a = alarms("end").single()
        Assert.assertEquals(AlarmManager.ELAPSED_REALTIME_WAKEUP to end, a.getType() to a.triggerAtMs)
        val count = notes.getNotification(2)
        Assert.assertEquals(1_500_000L, count.timeoutAfter)
        Assert.assertEquals("end", shadowOf(count.deleteIntent).savedIntent.action)
        Assert.assertTrue((count.flags and Notification.FLAG_ONGOING_EVENT) != 0)
        // أزاح إشعار العدّ بيده: لم يتمّ شيء، والموعد باقٍ
        pass(300); fire("end")
        Assert.assertNull(words(3)); Assert.assertEquals(end to end, alarms("end").single().triggerAtMs to alarms("end", false).single().triggerAtMs)
        pass(1200); fire("end")
        Assert.assertEquals("أتممت جلستك" to "افتح الساعة لتسجّل الوقت، أو أكمل القراءة.", words(3))
        Assert.assertEquals("end", notes.getNotification(3).channelId)
        Assert.assertNull(words(2)); Assert.assertTrue(alarms("end").isEmpty() && alarms("end", false).isEmpty())
        // المنبّه وانقضاء الإشعار يأتيان معًا، والإقلاع بعدهما
        shade.cancel(3); fire("end"); fire(Intent.ACTION_BOOT_COMPLETED)
        Assert.assertNull(words(3)); Assert.assertNull(words(2))
        // وقت إضافي: عدّ بلا موعد. والإنهاء يرفع كل شيء
        f.pause(); f.start()
        Assert.assertEquals(0L, notes.getNotification(2).timeoutAfter); Assert.assertTrue(alarms("end").isEmpty())
        f.reset()
        Assert.assertTrue(notes.allNotifications.isEmpty())
    }

    @Test fun aReaderBeforeTheClockHearsOneBell() {
        fun finish(): String { val f = Focus(app, "reader1"); f.reset(); f.aim(1); f.start(); pass(60); fire("end"); return notes.getNotification(3).channelId }
        Bell.facing = true
        Assert.assertEquals("clock", finish())
        app.getSystemService(AudioManager::class.java).ringerMode = AudioManager.RINGER_MODE_VIBRATE
        Assert.assertEquals("a silent phone has no bell of its own", "end", finish())
        Bell.facing = false
        app.getSystemService(AudioManager::class.java).ringerMode = AudioManager.RINGER_MODE_NORMAL
        Assert.assertEquals("end", finish())
    }

    @Test fun aRestartKeepsTheSessionAndItsEnd() {
        val f = Focus(app, "reader1"); f.aim(25); f.start()
        // أُطفئ الهاتف وعاد: ضاعت المنبّهات والإشعارات، ولم يبق إلا ساعة الحائط
        fun restart(n: Int, minutes: Int) {
            lose(); boot(n)
            app.getSharedPreferences("focus-reader1", 0).edit().putLong("from", System.currentTimeMillis() - minutes * 60_000L).commit()
            fire(Intent.ACTION_BOOT_COMPLETED)
        }
        restart(4, 10)
        val left = alarms("end").single().triggerAtMs - SystemClock.elapsedRealtime()
        Assert.assertTrue("$left", left in 890_000L..900_000L)
        Assert.assertEquals("ساعة القراءة تعمل", words(2)?.first)
        restart(5, 200)
        Assert.assertEquals("أتممت جلستك", words(3)?.first)
        Assert.assertNull(words(2))
        shade.cancel(3); fire(Intent.ACTION_TIME_CHANGED)
        Assert.assertNull("told already", words(3))
    }

    @Test fun theBreakTellsItsEndToo() {
        val f = Focus(app, "reader1"); f.aim(15); f.plan(2); f.start(); pass(900); fire("end")
        Assert.assertEquals("أتممت الجولة ١ من ٢", words(3)?.first)
        f.breathe()
        Assert.assertNull(words(3)); Assert.assertEquals("استراحة" to "أرِح عينيك قليلًا", words(2))
        Assert.assertEquals(SystemClock.elapsedRealtime() + 300_000L, alarms("end").single().triggerAtMs)
        pass(300); fire("end")
        Assert.assertEquals("حان وقت العودة للكتاب", words(3)?.first); Assert.assertNull(words(2))
        f.start()
        Assert.assertNull(words(3)); Assert.assertEquals("ساعة القراءة تعمل", words(2)?.first)
        f.reset()
        Assert.assertTrue(notes.allNotifications.isEmpty() && alarms("end").isEmpty())
    }

    @Test fun eachNotificationOpensItsOwnPageOnce() {
        keep(LocalDate.now().minusDays(1), 20); fire("daily")
        val f = Focus(app, "reader1"); f.start()
        Assert.assertEquals("read" to "focus", door(1) to door(2))
        f.erase()
        val tap = Intent().putExtra("open", "focus")
        Assert.assertEquals("focus", Bell.door(tap))
        Assert.assertEquals("back from the recent apps", "", Bell.door(tap.addFlags(Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY)))
    }

    private val stops = "هاتفك قد يوقف التطبيقات ليوفّر البطارية فلا يصل التذكير. المس هنا، ثم افتح «البطارية» واسمح لوقتي ثمين بالعمل في الخلفية."

    @Test(timeout = 540000) fun aPhoneThatStopsSleepingAppsSaysWhereToAllowThem() {
        Assert.assertFalse("an ordinary phone", Bell.stopped(app))
        ShadowBuild.setManufacturer("Xiaomi")
        shadowOf(app).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
        val a = launch(); shadowOf(a).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
        tap("حسابي"); waitFor("ذكّرني بوِردي")
        c.onNode(hasText("ذكّرني بوِردي") and isToggleable()).performSemanticsAction(SemanticsActions.OnClick); tick(16)
        waitFor("متى نذكّرك؟"); waitFor(stops)
        c.onNode(hasText(stops) and hasClickAction()).performSemanticsAction(SemanticsActions.OnClick); tick(4)
        Assert.assertEquals(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, shadowOf(a).nextStartedActivity.action)
        shadowOf(app.getSystemService(android.os.PowerManager::class.java)).setIgnoringBatteryOptimizations(app.packageName, true)
        Assert.assertFalse("allowed already", Bell.stopped(app))
    }

    @Test fun aClosedChannelIsNotCalledOpen() {
        Assert.assertFalse("not granted yet", Bell.allowed(app))
        Assert.assertTrue(Bell.mayAsk(app)); Bell.asked(app); Assert.assertFalse(Bell.mayAsk(app))
        shadowOf(app).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
        Assert.assertTrue(Bell.allowed(app) && Bell.allowed(app, Bell.END))
        shade.getNotificationChannel("daily").importance = NotificationManager.IMPORTANCE_NONE
        Assert.assertFalse(Bell.allowed(app)); Assert.assertTrue(Bell.allowed(app, Bell.END))
        notes.setNotificationsEnabled(false)
        Assert.assertFalse(Bell.allowed(app, Bell.END))
    }

    // ---------------------------------------------------------------- the same on the screen
    /** A phone passes every change on to the page by itself. Here the helper that does it does not outlive the first case of the process, and a page at rest draws no frames that would do it. */
    private fun tick(times: Int = 1) = repeat(times) { Snapshot.sendApplyNotifications(); c.mainClock.advanceTimeBy(48); shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(48)); Thread.sleep(6) }
    private fun nodes(text: String) = c.onAllNodes(hasText(text) or hasContentDescription(text), true)
    private fun seen(text: String) = nodes(text).fetchSemanticsNodes(false).isNotEmpty()
    private fun waitFor(text: String) { repeat(400) { if (seen(text)) return; tick() }; error("Missing $text") }
    private fun tap(text: String) { waitFor(text); nodes(text)[0].performTouchInput { click() }; tick(16) }
    private fun launch(door: String = ""): MainActivity {
        c.mainClock.autoAdvance = false
        ViewModelProvider.AndroidViewModelFactory::class.java.let { f -> f.declaredFields.single { java.lang.reflect.Modifier.isStatic(it.modifiers) && it.type == f }.apply { isAccessible = true }.set(null, null) }
        app.getSharedPreferences("shelf-guest", 0).edit().clear().putString("data", obj("hello" to true, "goal" to 20).toString()).commit()
        lateinit var a: MainActivity
        scene = ActivityScenario.launch<MainActivity>(Intent(app, MainActivity::class.java).putExtra("open", door)).onActivity { a = it }
        tick(110)
        return a
    }

    @Test(timeout = 540000) fun theFirstSessionAsksOnceAndGoesOn() {
        val a = launch("focus")
        waitFor("خيارات الجلسة"); tap("ابدأ"); tick(70)
        waitFor("توقّف")
        val asked = shadowOf(a).lastRequestedPermission
        Assert.assertEquals(listOf(Manifest.permission.POST_NOTIFICATIONS), asked.requestedPermissions.toList())
        Assert.assertEquals(1, alarms("end").size)
        // رفض: الساعة ماضية، ولا يُسأل ثانية، ولوح الخيارات يقول ما سيكون
        c.runOnUiThread { a.onRequestPermissionsResult(asked.requestCode, asked.requestedPermissions, intArrayOf(PackageManager.PERMISSION_DENIED)) }
        tap("توقّف"); tap("أكمل"); tick(50)
        Assert.assertSame(asked, shadowOf(a).lastRequestedPermission)
        scene!!.moveToState(Lifecycle.State.STARTED); scene!!.moveToState(Lifecycle.State.RESUMED); tick(6)
        tap("خيارات الجلسة")
        waitFor("الإشعارات مغلقة، فلن يصلك تنبيه انتهاء الجلسة")
    }

    @Test(timeout = 540000) fun theSettingSaysWhatThePhoneAllows() {
        Bell.remind(app, 1200)
        val a = launch(); tap("حسابي")
        val line = "الإشعارات مغلقة، فلن يصلك التذكير"
        val switch = hasText("تذكير كل يوم ٢٠:٠٠") and isToggleable()
        waitFor(line)
        c.onNode(switch).assertIsOff()
        c.onNode(hasText(line) and hasClickAction()).performSemanticsAction(SemanticsActions.OnClick); tick(4)
        Assert.assertEquals(Settings.ACTION_APP_NOTIFICATION_SETTINGS, shadowOf(a).nextStartedActivity.action)
        // فتحها هناك وعاد
        shadowOf(app).grantPermissions(Manifest.permission.POST_NOTIFICATIONS); shadowOf(a).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
        Assert.assertTrue("the phone allows it now", Bell.allowed(a))
        scene!!.moveToState(Lifecycle.State.STARTED); scene!!.moveToState(Lifecycle.State.RESUMED)
        tick(6)
        c.onNode(switch).assertIsOn()
        Assert.assertFalse(seen(line))
        // والتذكير يُطفأ ويُختار من جديد، ومعه سطر عن المنبّه الدقيق ما دام لم يُسمح به
        c.onNode(switch).performSemanticsAction(SemanticsActions.OnClick); tick(4)
        Assert.assertEquals(-1, Bell.time(app))
        c.onNode(hasText("ذكّرني بوِردي") and isToggleable()).performSemanticsAction(SemanticsActions.OnClick); tick(16)
        waitFor("متى نذكّرك؟")
        Assert.assertTrue(seen("قد يتأخر عن موعده. المس هنا ليصلك في وقته."))
        // وهاتف لا يوقف التطبيقات لا يُحذَّر صاحبه من شيء
        Assert.assertFalse(seen(stops))
    }
}
